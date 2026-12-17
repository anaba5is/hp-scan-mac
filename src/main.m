#import <Cocoa/Cocoa.h>
#import <PDFKit/PDFKit.h>
#include <sys/file.h>
#include <sys/stat.h>
#define UI(...)                                                                \
  dispatch_async(dispatch_get_main_queue(), ^{                                 \
    __VA_ARGS__;                                                               \
  })
static NSString *dir, *host, *resources;
static BOOL duplex, continuous, check;
static int fd;
#include <stdatomic.h>
static _Atomic bool cancelled;
static BOOL active, busy;
static NSStatusItem *bar;
static NSMenuItem *one, *two, *stopItem, *repeat, *quitItem;
static NSTextField *heading, *hint;
static void show(NSString *a, NSString *b) {
  heading.stringValue = a;
  hint.stringValue = b;
  bar.button.toolTip = [NSString stringWithFormat:@"HP Scan — %@. %@", a, b];
  bar.button.title = active ? (busy ? @" Scanning…" : @" Waiting") : @"";
  stopItem.title = continuous ? @"Stop Continuous Scanning" : @"Stop Waiting";
}
static void status(NSString *a, NSString *b) { UI(show(a, b)); }
static void fail(NSString *reason) {
  NSLog(@"%@", reason);
  if (check)
    exit(1);
  UI(show(@"Check scanner", @"Choose a scan mode to retry.");
     NSAlert *alert = [NSAlert new]; alert.messageText = @"HP Scan";
     alert.informativeText = reason; [NSApp activateIgnoringOtherApps:YES];
         [alert runModal]);
}
static NSString *request(NSString *endpoint, NSArray *extra) {
  NSTask *t = [NSTask new];
  t.launchPath = @"/usr/bin/curl";
  NSMutableArray *args = [@[
    @"-q", @"--noproxy", @"*", @"-kfSs", @"--pinnedpubkey",
    [resources stringByAppendingPathComponent:@"key.pem"], @"--connect-timeout",
    @"4", @"--max-time", [endpoint hasSuffix:@"NextDocument"] ? @"1800" : @"15"
  ] mutableCopy];
  [args addObjectsFromArray:extra];
  [args addObject:[NSString
                      stringWithFormat:@"https://%@/eSCL/%@", host, endpoint]];
  t.arguments = args;
  NSPipe *p = [NSPipe pipe];
  t.standardOutput = p;
  if (![t launchAndReturnError:nil])
    return nil;
  NSData *d = [p.fileHandleForReading readDataToEndOfFile];
  [t waitUntilExit];
  return t.terminationStatus
             ? nil
             : [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
}
static BOOL valid(NSString *file) {
  PDFDocument *d =
      [[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:file]];
  return d.pageCount > 0 && [d pageAtIndex:d.pageCount - 1] != nil;
}
static NSString *sensor(void) {
  NSString *s = request(@"ScannerStatus", @[]);
  if (!s)
    return nil;
  if ([s containsString:@"ScannerAdfLoaded"] && [s containsString:@">Idle<"])
    return @"loaded";
  if ([s containsString:@"ScannerAdfEmpty"])
    return @"empty";
  return @"busy";
}
static BOOL scan(void) {
  NSString *tmp = [dir
      stringByAppendingPathComponent:[NSString
                                         stringWithFormat:@".%@.part",
                                                          NSUUID.UUID
                                                              .UUIDString]];
  int out =
      open(tmp.fileSystemRepresentation, O_CREAT | O_EXCL | O_WRONLY, 0600);
  if (out < 0) {
    fail(@"Allow access to Documents in System Settings and check available "
         @"disk space.");
    return NO;
  }
  close(out);
  dispatch_sync(dispatch_get_main_queue(), ^{
    if (!cancelled) {
      busy = YES;
      stopItem.enabled = quitItem.enabled = NO;
    }
  });
  if (cancelled) {
    unlink(tmp.fileSystemRepresentation);
    return NO;
  }
  status(duplex ? @"Scanning both sides" : @"Scanning front sides",
         @"Leave the app open while the printer prepares your PDF.");
  NSString *headers = request(@"ScanJobs", @[
    @"-D", @"-", @"-o", @"/dev/null", @"-H", @"Content-Type: text/xml",
    @"--data-binary",
    [@"@" stringByAppendingString:[resources stringByAppendingPathComponent:
                                                 (duplex ? @"duplex.xml"
                                                         : @"ticket.xml")]]
  ]);
  NSRegularExpression *rx = [NSRegularExpression
      regularExpressionWithPattern:
          @"(?im)^location: [^\\r\\n]*?/eSCL/(ScanJobs/[a-z0-9_-]+)"
                           options:0
                             error:nil];
  NSTextCheckingResult *match =
      headers ? [rx firstMatchInString:headers
                               options:0
                                 range:NSMakeRange(0, headers.length)]
              : nil;
  if (!match) {
    unlink(tmp.fileSystemRepresentation);
    fail(@"Couldn’t confirm the scan job. Check the feeder and printer screen "
         @"before reopening HP Scan.");
    return NO;
  }
  NSString *job = [headers substringWithRange:[match rangeAtIndex:1]];
  if (!request([job stringByAppendingString:@"/NextDocument"],
               @[ @"-o", tmp ]) ||
      !valid(tmp)) {
    fail(@"The transfer didn’t produce a readable PDF. Check the printer. "
         @"Partial data may remain in HP Scans.");
    return NO;
  }
  NSDateFormatter *f = [NSDateFormatter new];
  f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
  f.dateFormat = @"yyyy-MM-dd_HH-mm-ss";
  NSString *file =
      [dir stringByAppendingPathComponent:
               [NSString stringWithFormat:@"HP Scan %@.pdf",
                                          [f stringFromDate:NSDate.date]]];
  if (link(tmp.fileSystemRepresentation, file.fileSystemRepresentation)) {
    fail([@"PDF retained at " stringByAppendingString:tmp]);
    return NO;
  }
  unlink(tmp.fileSystemRepresentation);
  UI([[NSWorkspace sharedWorkspace]
         activateFileViewerSelectingURLs:@[ [NSURL fileURLWithPath:file] ]];
     busy = NO; stopItem.enabled = quitItem.enabled = YES;
     show(@"PDF saved", continuous
                            ? @"Ready for another stack. Stop before copying."
                            : @"Your PDF is in Documents → HP Scans."););
  return YES;
}
static void runScanner(void) {
  NSString *device = [NSString
      stringWithContentsOfFile:[resources
                                   stringByAppendingPathComponent:@"device.txt"]
                      encoding:NSUTF8StringEncoding
                         error:nil];
  NSArray *settings = [device componentsSeparatedByString:@"\n"];
  if (settings.count < 2 || ![settings[1] length]) {
    fail(@"Printer pairing is missing. Run setup again.");
    return;
  }
  host = settings[0];
  NSString *uuid = [settings[1] lowercaseString];
  NSDate *end = [NSDate dateWithTimeIntervalSinceNow:300];
  for (int i = 0; i < 4; i++) {
    if (cancelled)
      return;

    NSString *caps = request(@"ScannerCapabilities", @[]);
    if ([[caps lowercaseString] containsString:uuid]) {
      if (duplex && ![caps containsString:@"AdfDuplexInputCaps"]) {
        fail(@"This feeder does not advertise two-sided scanning. Try "
             @"one-sided mode.");
        return;
      }
      break;
    }
    if (i == 3) {
      fail(@"Wake the HP, check Wi-Fi and allow Local Network access for HP "
           @"Scan. Then reopen the app.");
      return;
    }
    sleep(1);
  }
  if (check) {
    NSString *s = sensor();
    NSLog(@"Status %@", s);
    exit(s ? 0 : 1);
  }
  int errors = 0;
  while (continuous || end.timeIntervalSinceNow > 0) {
    if (cancelled)
      return;
    @autoreleasepool {
      NSString *s = sensor();
      if (!s) {
        if (++errors >= 4) {
          fail(@"Connection lost. Check Wi-Fi and reopen HP Scan.");
          return;
        }
        status(@"Reconnecting…", @"Checking the printer again.");
        sleep(2);
        continue;
      }
      errors = 0;
      if ([s isEqual:@"loaded"]) {
        status(@"Paper detected",
               @"Scanning in four seconds. Choose Stop to cancel.");
        sleep(4);
        if (cancelled)
          return;
        if ([sensor() isEqual:@"loaded"]) {
          if (!scan() || !continuous)
            return;
          sleep(3);
        }
      } else if ([s isEqual:@"empty"])
        status(
            continuous ? @"Continuous scanning is on" : @"Load the top feeder",
            continuous
                ? @"Every stack will be scanned. Stop before copying or faxing."
                : @"Load pages face up within five minutes. Scanning will "
                  @"start automatically.");
      else
        status(@"Check the printer", @"Waiting for the scanner to be ready. "
                                     @"Check for a jam or another job.");
      sleep(2);
    }
  }
  status(@"No paper detected", @"Choose a mode to start again.");
}
@interface App : NSObject <NSApplicationDelegate>
@end
@implementation App
- (NSMenuItem *)item:(NSString *)name
                icon:(NSString *)symbol
              action:(SEL)action {
  NSMenuItem *i = [[NSMenuItem alloc] initWithTitle:name
                                             action:action
                                      keyEquivalent:@""];
  i.target = self;
  if (symbol)
    i.image = [NSImage imageWithSystemSymbolName:symbol
                        accessibilityDescription:nil];
  [bar.menu addItem:i];
  return i;
}
- (void)folder:(id)sender {
  [[NSFileManager defaultManager] createDirectoryAtPath:dir
                            withIntermediateDirectories:YES
                                             attributes:nil
                                                  error:nil];
  [[NSWorkspace sharedWorkspace] openURL:[NSURL fileURLWithPath:dir]];
}
- (void)quit:(id)sender {
  if (!busy)
    [NSApp terminate:nil];
}
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)app {
  return busy ? NSTerminateCancel : NSTerminateNow;
}
- (void)stop:(id)sender {
  if (!busy) {
    cancelled = YES;
    stopItem.enabled = NO;
    show(@"Stopping…", @"");
  }
}
- (void)begin:(NSMenuItem *)sender {
  if (active)
    return;
  if (![[NSFileManager defaultManager] createDirectoryAtPath:dir
                                 withIntermediateDirectories:YES
                                                  attributes:nil
                                                       error:nil] ||
      ![[NSFileManager defaultManager] isWritableFileAtPath:dir]) {
    fail(@"Allow HP Scan to save files in Documents, then try again.");
    return;
  }
  duplex = sender == two;
  continuous = repeat.state == NSControlStateValueOn;
  cancelled = NO;
  active = YES;
  one.enabled = two.enabled = repeat.enabled = NO;
  stopItem.hidden = NO;
  stopItem.enabled = YES;
  show(@"Connecting…", @"Checking the top feeder.");
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    @autoreleasepool {
      runScanner();
    }
    UI(active = busy = NO;
       one.enabled = two.enabled = repeat.enabled = quitItem.enabled = YES;
       repeat.state = NSControlStateValueOff; stopItem.hidden = YES;
       bar.button.title = @"";
       if (cancelled) show(@"Stopped", @"Ready for another stack."););
  });
}
- (void)toggle:(NSMenuItem *)sender {
  sender.state = sender.state == NSControlStateValueOn ? NSControlStateValueOff
                                                       : NSControlStateValueOn;
  show(sender.state ? @"Continuous mode selected" : @"Ready to scan",
       sender.state ? @"Choose sides to start. Stop before copying."
                    : @"Load pages face up in the top feeder.");
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app
                    hasVisibleWindows:(BOOL)flag {
  [bar.button performClick:nil];
  return NO;
}
- (void)applicationDidFinishLaunching:(NSNotification *)note {
  bar = [NSStatusBar.systemStatusBar
      statusItemWithLength:NSVariableStatusItemLength];
  NSImage *image = [NSImage imageWithSystemSymbolName:@"scanner"
                             accessibilityDescription:@"HP Scan"];
  if (!image)
    image = [NSImage imageWithSystemSymbolName:@"doc.viewfinder"
                      accessibilityDescription:@"HP Scan"];
  if (!image)
    image = NSApp.applicationIconImage;
  image.size = NSMakeSize(19, 18);
  image.template = YES;
  bar.button.image = image;
  bar.button.imagePosition = NSImageLeft;
  bar.menu = [[NSMenu alloc] initWithTitle:@"HP Scan"];
  bar.menu.autoenablesItems = NO;
  NSMenuItem *header = [self item:@"HP Scan" icon:nil action:NULL];
  header.enabled = NO;
  NSView *v = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 306, 84)];
  NSImageView *icon =
      [NSImageView imageViewWithImage:NSApp.applicationIconImage];
  icon.frame = NSMakeRect(12, 32, 46, 46);
  [v addSubview:icon];
  heading = [NSTextField labelWithString:@""];
  heading.font = [NSFont boldSystemFontOfSize:15];
  heading.frame = NSMakeRect(64, 53, 235, 23);
  [v addSubview:heading];
  NSTextField *sub =
      [NSTextField labelWithString:@"HP Scan   ·   Color PDF   ·   300 dpi"];
  sub.textColor = NSColor.secondaryLabelColor;
  sub.font = [NSFont systemFontOfSize:12];
  sub.frame = NSMakeRect(64, 34, 232, 20);
  [v addSubview:sub];
  hint = [NSTextField wrappingLabelWithString:@""];
  hint.font = [NSFont systemFontOfSize:12];
  hint.frame = NSMakeRect(17, 0, 278, 32);
  [v addSubview:hint];
  header.view = v;
  [bar.menu addItem:NSMenuItem.separatorItem];
  one = [self item:@"Scan One Side" icon:@"doc" action:@selector(begin:)];
  two = [self item:@"Scan Both Sides"
              icon:@"doc.on.doc"
            action:@selector(begin:)];
  stopItem = [self item:@"Stop Waiting"
                   icon:@"stop.circle"
                 action:@selector(stop:)];
  stopItem.hidden = YES;
  [bar.menu addItem:NSMenuItem.separatorItem];
  [self item:@"Open HP Scans" icon:@"folder" action:@selector(folder:)];
  repeat = [self item:@"Keep Scanning Stacks"
                 icon:@"repeat"
               action:@selector(toggle:)];
  [bar.menu addItem:NSMenuItem.separatorItem];
  quitItem = [self item:@"Quit HP Scan" icon:@"power" action:@selector(quit:)];
  show(@"Ready to scan", @"Load pages face up in the top feeder.");
  if ([NSProcessInfo.processInfo.arguments containsObject:@"--continuous"])
    [self toggle:repeat];
  // Explicit launch arguments also exercise the same menu actions in hardware
  // tests.
  if ([NSProcessInfo.processInfo.arguments containsObject:@"--scan-both"])
    [bar.menu performActionForItemAtIndex:[bar.menu indexOfItem:two]];
  else if ([NSProcessInfo.processInfo.arguments containsObject:@"--scan-one"])
    [bar.menu performActionForItemAtIndex:[bar.menu indexOfItem:one]];
}
@end

int main(int argc, char **argv) {
  @autoreleasepool {
    umask(077);
    resources = NSBundle.mainBundle.resourcePath;
    dir = [NSHomeDirectory()
        stringByAppendingPathComponent:@"Documents/HP Scans"];
    if (argc > 2 && !strcmp(argv[1], "--validate"))
      return valid(@(argv[2])) ? 0 : 1;

    check = argc > 1 && !strcmp(argv[1], "--check");
    continuous = argc > 1 && !strcmp(argv[1], "--continuous");
    if (check) {
      runScanner();
      return 1;
    }
    fd = open(
        [[NSTemporaryDirectory()
            stringByAppendingPathComponent:@"io.github.anaba5is.hp-scan.lock"]
            fileSystemRepresentation],
        O_RDWR | O_CREAT, 0600);
    if (fd < 0 || flock(fd, LOCK_EX | LOCK_NB))
      return 1;
    static App *app;
    app = [App new];
    [NSApplication sharedApplication];
    NSApp.delegate = app;
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    [NSApp run];
    (void)app;
    return 0;
  }
}
