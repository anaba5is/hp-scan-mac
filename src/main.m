#import "Names.h"
#import <Cocoa/Cocoa.h>
static NSString *requestedName;
static NSTextField *nameField;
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
static NSButton *one, *two, *stopItem, *repeat, *quitItem, *refresh;
static NSTextField *heading, *hint, *connection, *subtitle;
static NSImageView *indicator;
static NSPopover *panel;
static NSString *uuid;
static BOOL probing, sticky;
static NSUInteger generation;

static NSColor *teal(void) {
  return [NSColor colorWithSRGBRed:0.01 green:0.43 blue:0.42 alpha:1];
}
static NSImage *symbol(NSString *name, CGFloat size) {
  return [[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil]
      imageWithSymbolConfiguration:
          [NSImageSymbolConfiguration
              configurationWithPointSize:size
                                  weight:NSFontWeightMedium]];
}
static void badge(NSString *text, NSColor *color, NSString *mark) {
  connection.stringValue = text;
  connection.textColor = color;
  indicator.image = symbol(mark, 16);
  indicator.contentTintColor = color;
}
static void show(NSString *a, NSString *b) {
  heading.stringValue = a;
  hint.stringValue = b;
  bar.button.toolTip = [NSString stringWithFormat:@"HP Scan — %@. %@", a, b];
  bar.button.title = active ? (busy ? @" Scanning…" : @" Waiting") : @"";
  stopItem.title = continuous ? @"Stop scanning stacks" : @"Stop waiting";
}
static void status(NSString *a, NSString *b) {
  UI(show(a, b); if (busy)
         badge(@"Scanning", NSColor.systemBlueColor, @"doc.text.viewfinder"););
}
static void fail(NSString *reason) {
  NSLog(@"%@", reason);
  if (check)
    exit(1);
  UI(sticky = YES; show(@"Scan stopped", reason);
     badge(@"Check scanner", NSColor.systemOrangeColor,
           @"exclamationmark.triangle.fill");
     bar.button.title = @" !";);
}

#import "Status.h"
static NSString *advice(NSString *s);
static NSString *request(NSString *endpoint, NSArray *extra) {
  NSTask *t = [NSTask new];
  t.launchPath = @"/usr/bin/curl";
  NSMutableArray *args = [@[
    @"-q", @"--noproxy", @"*", @"-kfSs", @"--pinnedpubkey",
    [resources stringByAppendingPathComponent:@"key.pem"], @"--connect-timeout",
    @"4", @"--max-time",
    [endpoint hasSuffix:@"NextDocument"]
        ? @"1800"
        : ([endpoint isEqual:@"ScannerStatus"] ? @"6" : @"15")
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
  return parseStatus(request(@"ScannerStatus", @[]));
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
    fail(advice(sensor())
             ?: @"The transfer didn’t produce a readable PDF. Check the "
                @"printer. "
                @"Partial data may remain in HP Scans.");
    return NO;
  }
  NSString *file = publishPDF(tmp, dir, requestedName);
  if (!file && requestedName.length)
    file = publishPDF(tmp, dir, @"");
  if (!file) {
    fail([@"PDF retained at " stringByAppendingString:tmp]);
    return NO;
  }
  UI(nameField.stringValue = @"");
  UI([[NSWorkspace sharedWorkspace]
         activateFileViewerSelectingURLs:@[ [NSURL fileURLWithPath:file] ]];
     busy = NO; stopItem.enabled = quitItem.enabled = YES;
     show(@"PDF saved", continuous
                            ? @"Ready for another stack. Stop before copying."
                            : @"Your PDF is in Documents → HP Scans."););
  return YES;
}
static void runScanner(void) {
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
           @"Scan. Then press refresh.");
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
        UI(badge(@"Reconnecting", NSColor.systemOrangeColor, @"wifi.slash"));
        if (++errors >= 4) {
          fail(@"Connection lost. Check Wi-Fi and reopen HP Scan.");
          return;
        }
        status(@"Reconnecting…", @"Checking the printer again.");
        sleep(2);
        continue;
      }
      errors = 0;
      if (advice(s)) {
        fail(advice(s));
        return;
      }
      UI(badge(@"Connected", NSColor.systemGreenColor,
               @"checkmark.circle.fill"));
      if ([s isEqual:@"loaded"]) {
        status(@"Paper detected",
               @"Scanning in four seconds. Choose Stop to cancel.");
        sleep(4);
        if (cancelled)
          return;
        NSString *confirm = sensor();
        if (advice(confirm)) {
          fail(advice(confirm));
          return;
        }
        if ([confirm isEqual:@"loaded"]) {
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
@interface ScanButton : NSButton
@end
@implementation ScanButton
- (void)drawRect:(NSRect)dirty {
  NSRect box = NSInsetRect(self.bounds, 3, 3);
  NSBezierPath *bg = [NSBezierPath bezierPathWithRoundedRect:box
                                                     xRadius:14
                                                     yRadius:14];
  [(self.highlighted
        ? [teal() blendedColorWithFraction:0.2 ofColor:NSColor.blackColor]
        : (self.enabled ? teal()
                        : [NSColor colorWithWhite:0.45 alpha:0.12])) setFill];
  [bg fill];
  NSColor *ink =
      self.enabled ? NSColor.whiteColor : NSColor.secondaryLabelColor;
  // Paired sheets distinguish the duplex control even without color.
  CGFloat cx = NSMidX(box);
  [ink setStroke];
  for (int i = 0; i <= self.tag; i++) {
    NSRect paper = NSMakeRect(cx - 9 + (self.tag ? (i ? 3 : -3) : 0),
                              40 + (self.tag ? (i ? -2 : 3) : 0), 18, 23);
    NSBezierPath *p = [NSBezierPath bezierPathWithRoundedRect:paper
                                                      xRadius:3
                                                      yRadius:3];
    p.lineWidth = 1.6;
    if (i) {
      [(self.enabled ? teal() : NSColor.windowBackgroundColor) setFill];
      [p fill];
    }
    [ink setStroke];
    [p stroke];
    for (int j = 0; j < 3; j++) {
      CGFloat y = paper.origin.y + 16 - 4 * j;
      [NSBezierPath
          strokeLineFromPoint:NSMakePoint(paper.origin.x + 4, y)
                      toPoint:NSMakePoint(paper.origin.x + (j == 2 ? 11 : 14),
                                          y)];
    }
  }
  NSDictionary *attrs = @{
    NSForegroundColorAttributeName : ink,
    NSFontAttributeName : [NSFont systemFontOfSize:14
                                            weight:NSFontWeightSemibold]
  };
  [self.title
         drawAtPoint:NSMakePoint(
                         cx - [self.title sizeWithAttributes:attrs].width / 2,
                         15)
      withAttributes:attrs];
}
@end
static NSTextField *label(NSString *text, NSRect frame, CGFloat size,
                          NSFontWeight weight) {
  NSTextField *l = [NSTextField wrappingLabelWithString:text];
  l.frame = frame;
  l.font = [NSFont systemFontOfSize:size weight:weight];
  [panel.contentViewController.view addSubview:l];
  return l;
}
static NSButton *actionButton(NSString *text, NSString *icon, NSRect frame,
                              id target, SEL action) {
  NSButton *b = [NSButton buttonWithTitle:text
                                    image:symbol(icon, 14)
                                   target:target
                                   action:action];
  b.frame = frame;
  b.bordered = NO;
  b.imagePosition = text.length ? NSImageLeading : NSImageOnly;
  b.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
  [panel.contentViewController.view addSubview:b];
  return b;
}
static NSString *advice(NSString *s) {
  return s ? @{
    @"jam" : @"Remove jammed pages from the top feeder, then close the cover.",
    @"cover" : @"Close the feeder cover and check the printer screen.",
    @"multi" : @"Separate the sheets, align the edges and reload the feeder.",
    @"stopped" : @"Check the message on the printer screen, then try again."
  }[s]
           : nil;
}
static void displayReading(NSString *s) {
  BOOL loaded = [s isEqual:@"loaded"], empty = [s isEqual:@"empty"];
  one.enabled = two.enabled = loaded || empty;
  if (!s) {
    badge(@"Offline", NSColor.systemRedColor, @"wifi.slash");
    show(@"Can’t reach the printer",
         @"Wake the HP and check Wi-Fi. Allow Local Network access for HP "
         @"Scan, then press refresh.");
  } else if (loaded || empty) {
    badge(@"Connected", NSColor.systemGreenColor, @"checkmark.circle.fill");
    show(loaded ? @"Paper ready" : @"Feeder empty",
         loaded ? @"Choose which sides to scan. Your stack will be saved as "
                  @"one PDF."
                : @"Place pages face up in the top feeder. You can also choose "
                  @"a mode first.");
  } else if (advice(s)) {
    badge(@"Needs attention", NSColor.systemOrangeColor,
          @"exclamationmark.triangle.fill");
    show([s isEqual:@"jam"]
             ? @"Paper jam"
             : ([s isEqual:@"cover"] ? @"Cover open" : @"Check the feeder"),
         advice(s));
  } else {
    badge(@"Connected", NSColor.systemOrangeColor, @"clock.fill");
    show(@"Printer busy", @"Wait for the current job to finish. This panel "
                          @"checks again automatically.");
  }
}
@interface App : NSObject <NSApplicationDelegate, NSPopoverDelegate>
@property(nonatomic, strong) NSTimer *timer;
@end
@implementation App
- (void)probe:(id)sender {
  if (active || probing)
    return;
  if (sender == refresh) {
    sticky = NO;
    bar.button.title = @"";
  }
  if (sticky)
    return;
  NSUInteger token = generation;
  probing = YES;
  refresh.enabled = NO;
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
    @autoreleasepool {
      NSString *reading = sensor();
      UI(probing = NO; refresh.enabled = !active;
         if (!active && token == generation) displayReading(reading););
    }
  });
}
- (void)popoverDidClose:(NSNotification *)n {
  [self.timer invalidate];
  self.timer = nil;
  generation++;
}
- (void)present:(id)sender {
  if (panel.shown) {
    [panel performClose:nil];
    return;
  }
  [NSApp activateIgnoringOtherApps:YES];
  [panel showRelativeToRect:bar.button.bounds
                     ofView:bar.button
              preferredEdge:NSRectEdgeMinY];
  if (!active && !sticky) {
    one.enabled = two.enabled = NO;
    badge(@"Checking…", NSColor.secondaryLabelColor,
          @"arrow.triangle.2.circlepath");
    show(@"Checking the feeder",
         @"Looking for your printer on the local network.");
  }
  [self probe:nil];
  self.timer = [NSTimer scheduledTimerWithTimeInterval:4
                                               repeats:YES
                                                 block:^(NSTimer *t) {
                                                   [self probe:nil];
                                                 }];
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
- (void)begin:(NSButton *)sender {
  if (active)
    return;
  generation++;
  sticky = NO;
  if (![[NSFileManager defaultManager] createDirectoryAtPath:dir
                                 withIntermediateDirectories:YES
                                                  attributes:nil
                                                       error:nil] ||
      ![[NSFileManager defaultManager] isWritableFileAtPath:dir]) {
    fail(@"Allow Documents access in System Settings → Privacy & Security → "
         @"Files & Folders.");
    return;
  }
  requestedName = scanName(nameField.stringValue);
  if (!requestedName) {
    show(@"Choose a shorter name", @"Use a name like Car insurance. Avoid "
                                   @"slashes, colons and a leading dot.");
    [nameField selectText:nil];
    return;
  }
  nameField.enabled = NO;
  duplex = sender == two;
  continuous = repeat.state == NSControlStateValueOn;
  cancelled = NO;
  active = YES;
  one.hidden = two.hidden = YES;
  refresh.enabled = repeat.enabled = NO;
  stopItem.hidden = NO;
  stopItem.enabled = YES;
  badge(@"Checking…", NSColor.secondaryLabelColor, @"clock");
  show(@"Connecting…", @"Checking the printer and top feeder.");
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    @autoreleasepool {
      runScanner();
    }
    UI(
        active = busy = continuous = NO; nameField.enabled = YES;
        requestedName = nil; one.hidden = two.hidden = NO;
        refresh.enabled = repeat.enabled = quitItem.enabled = YES;
        repeat.state = NSControlStateValueOff; [self toggle:repeat];
        stopItem.hidden = YES; bar.button.title = sticky ? @" !" : @"";
        if (cancelled) show(@"Stopped", @"No more pages will be scanned.");
        if (!sticky) {
          badge(@"Ready", NSColor.secondaryLabelColor, @"checkmark.circle");
          [self probe:nil];
        } else {
          one.enabled = two.enabled = NO;
          if (!panel.shown)
            [self present:nil];
        });
  });
}
- (void)toggle:(NSButton *)sender {
  subtitle.stringValue = sender.state
                             ? @"Stop before copying or faxing."
                             : @"One PDF per stack  ·  Color  ·  300 dpi";
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app
                    hasVisibleWindows:(BOOL)flag {
  if (!panel.shown)
    [self present:nil];
  return NO;
}
- (void)applicationDidFinishLaunching:(NSNotification *)note {
  bar = [NSStatusBar.systemStatusBar
      statusItemWithLength:NSVariableStatusItemLength];
  NSImage *icon = symbol(@"scanner", 16) ?: symbol(@"doc.viewfinder", 16);
  icon.template = YES;
  bar.button.image = icon;
  bar.button.imagePosition = NSImageLeft;
  bar.button.toolTip = @"HP Scan";
  [bar.button setAccessibilityLabel:@"HP Scan"];
  bar.button.target = self;
  bar.button.action = @selector(present:);
  panel = [NSPopover new];
  panel.behavior = NSPopoverBehaviorTransient;
  panel.delegate = self;
  NSViewController *vc = [NSViewController new];
  vc.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 356, 434)];
  panel.contentViewController = vc;
  NSImageView *logo =
      [NSImageView imageViewWithImage:NSApp.applicationIconImage];
  logo.frame = NSMakeRect(14, 369, 54, 54);
  [vc.view addSubview:logo];
  label(@"HP Scan", NSMakeRect(74, 393, 210, 26), 19, NSFontWeightBold);
  indicator = [[NSImageView alloc] initWithFrame:NSMakeRect(75, 372, 16, 16)];
  [vc.view addSubview:indicator];
  connection =
      label(@"", NSMakeRect(96, 369, 196, 21), 13, NSFontWeightSemibold);
  refresh = actionButton(@"", @"arrow.clockwise", NSMakeRect(298, 376, 40, 36),
                         self, @selector(probe:));
  refresh.toolTip = @"Check printer again";
  [refresh setAccessibilityLabel:refresh.toolTip];
  heading = label(@"", NSMakeRect(22, 326, 318, 30), 20, NSFontWeightSemibold);
  hint = label(@"", NSMakeRect(22, 269, 314, 55), 13, NSFontWeightRegular);
  hint.textColor = NSColor.secondaryLabelColor;

  label(@"PDF name", NSMakeRect(22, 245, 92, 22), 13, NSFontWeightSemibold);
  label(@"Optional", NSMakeRect(98, 245, 180, 22), 12, NSFontWeightRegular)
      .textColor = NSColor.secondaryLabelColor;
  nameField = [[NSTextField alloc] initWithFrame:NSMakeRect(20, 209, 315, 32)];
  nameField.bezelStyle = NSTextFieldRoundedBezel;
  nameField.controlSize = NSControlSizeLarge;
  nameField.font = [NSFont systemFontOfSize:14];
  nameField.placeholderString = @"Use date and time";
  nameField.toolTip =
      @"Leave blank for a timestamp. Repeated names get a number.";
  nameField.usesSingleLineMode = YES;
  [nameField setAccessibilityLabel:@"PDF name (optional)"];
  [vc.view addSubview:nameField];
  for (int i = 0; i < 2; i++) {
    ScanButton *b = [[ScanButton alloc]
        initWithFrame:NSMakeRect(16 + 164 * i, 121, 160, 83)];
    b.tag = i;
    b.title = i ? @"Scan both sides" : @"Scan one side";
    b.target = self;
    b.action = @selector(begin:);
    b.bordered = NO;
    b.enabled = NO;
    [vc.view addSubview:b];
    if (i)
      two = b;
    else
      one = b;
  }
  stopItem = actionButton(@"Stop waiting", @"stop.circle",
                          NSMakeRect(20, 138, 316, 45), self, @selector(stop:));
  stopItem.bordered = YES;
  stopItem.hidden = YES;
  repeat = [NSButton checkboxWithTitle:@"Keep scanning new stacks"
                                target:self
                                action:@selector(toggle:)];
  repeat.frame = NSMakeRect(20, 89, 311, 24);
  [vc.view addSubview:repeat];
  subtitle = label(@"One PDF per stack  ·  Color  ·  300 dpi",
                   NSMakeRect(42, 66, 300, 21), 12, NSFontWeightRegular);
  subtitle.textColor = NSColor.secondaryLabelColor;
  NSBox *line = [NSBox new];
  line.boxType = NSBoxSeparator;
  line.frame = NSMakeRect(20, 55, 316, 1);
  [vc.view addSubview:line];
  actionButton(@" Open HP Scans", @"folder", NSMakeRect(12, 10, 143, 34), self,
               @selector(folder:));
  quitItem = actionButton(@"Quit", @"power", NSMakeRect(271, 10, 69, 34), self,
                          @selector(quit:));
  if ([NSProcessInfo.processInfo.arguments containsObject:@"--show"])
    [self present:nil];
  if ([NSProcessInfo.processInfo.arguments containsObject:@"--scan-both"])
    [self begin:two];
  else if ([NSProcessInfo.processInfo.arguments containsObject:@"--scan-one"])
    [self begin:one];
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
    NSString *device =
        [NSString stringWithContentsOfFile:
                      [resources stringByAppendingPathComponent:@"device.txt"]
                                  encoding:NSUTF8StringEncoding
                                     error:nil];
    NSArray *settings = [device componentsSeparatedByString:@"\n"];
    if (settings.count < 2 || ![settings[1] length])
      return 1;
    host = settings[0];
    uuid = [settings[1] lowercaseString];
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
