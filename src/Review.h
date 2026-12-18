#pragma once
#import "Names.h"
#include <stdio.h>
#include <sys/stat.h>

// Never replace an existing document. A failed rename keeps the source intact.
static NSString *renameReviewed(NSString *source, NSString *base) {
  NSString *destination = source.stringByDeletingLastPathComponent;
  if (!base.length || ![scanName(base) isEqual:base])
    return nil;
  for (int n = 1; n <= 10000; n++) {
    NSString *name = n == 1 ? [base stringByAppendingString:@".pdf"]
                            : [NSString stringWithFormat:@"%@ %d.pdf", base, n];
    NSString *path = [destination stringByAppendingPathComponent:name];
    if ([path isEqual:source])
      return source;
    if (renamex_np(source.fileSystemRepresentation,
                   path.fileSystemRepresentation, RENAME_EXCL) == 0)
      return path;
    if (errno != EEXIST)
      return nil;
  }
  return nil;
}
#ifndef TEST_RENAME
#import <Cocoa/Cocoa.h>
#import <PDFKit/PDFKit.h>

static NSMutableSet *reviews;
@interface Review : NSObject <NSWindowDelegate, NSTextFieldDelegate>
@property(strong) NSWindow *window;
@property(strong) NSTextField *name, *message, *page;
@property(strong) NSButton *prev, *next, *saveButton;
@property(strong) PDFView *view;
@property(copy) NSString *file;
@property(assign) struct stat initial;
@end

@implementation Review
- (void)windowWillClose:(NSNotification *)note {
  [NSNotificationCenter.defaultCenter removeObserver:self];
  self.view.document = nil;
  [reviews removeObject:self];
}
- (void)refreshPage:(NSNotification *)note {
  PDFDocument *doc = self.view.document;
  PDFPage *current =
      [self.view pageForPoint:NSMakePoint(NSMidX(self.view.bounds),
                                          NSMidY(self.view.bounds))
                      nearest:YES]
          ?: self.view.currentPage;
  if (!current || !doc.pageCount)
    return;
  NSUInteger index = [doc indexForPage:current];
  if (index >= doc.pageCount)
    return;
  self.page.stringValue =
      [NSString stringWithFormat:@"Page %lu of %lu", (unsigned long)index + 1,
                                 (unsigned long)doc.pageCount];
  self.prev.enabled = index > 0;
  self.next.enabled = index + 1 < doc.pageCount;
}
- (void)navigate:(NSButton *)sender {
  PDFPage *page = [self.view pageForPoint:NSMakePoint(NSMidX(self.view.bounds),
                                                      NSMidY(self.view.bounds))
                                  nearest:YES]
                      ?: self.view.currentPage;
  NSInteger target = (NSInteger)[self.view.document indexForPage:page] +
                     (sender == self.next ? 1 : -1);
  if (target >= 0 && target < (NSInteger)self.view.document.pageCount)
    [self.view goToPage:[self.view.document pageAtIndex:target]];
  [self refreshPage:nil];
}
- (void)problem:(NSString *)text {
  self.message.textColor = NSColor.systemOrangeColor;
  self.message.stringValue = text;
  NSAccessibilityPostNotificationWithUserInfo(
      self.window, NSAccessibilityAnnouncementRequestedNotification, @{
        NSAccessibilityAnnouncementKey : text,
        NSAccessibilityPriorityKey : @(NSAccessibilityPriorityHigh)
      });
}
- (void)zoom:(NSButton *)b {
  if (b.tag == 3)
    self.view.autoScales = YES;
  else if (b.tag == 2)
    [self.view zoomOut:nil];
  else
    [self.view zoomIn:nil];
}
- (void)controlTextDidChange:(NSNotification *)note {
  [self updateHint];
}
- (void)updateHint {
  self.message.textColor = NSColor.secondaryLabelColor;
  NSString *base = scanName(self.name.stringValue);
  if (!base) {
    [self
        problem:
            @"Use a short name without slashes, colons or a dot at the start."];
    return;
  }
  self.message.stringValue =
      base.length
          ? @"The app adds .pdf and numbers duplicate names automatically."
          : [@"Leave blank to keep "
                stringByAppendingString:self.file.lastPathComponent];
}
- (void)finish:(NSButton *)sender {
  if (sender != self.saveButton)
    return;

  NSString *base = scanName(self.name.stringValue);
  if (base && !base.length)
    base = self.file.lastPathComponent.stringByDeletingPathExtension;
  if (!base.length) {
    [self problem:@"Enter a short name without slashes or colons."];
    [self.name selectText:nil];
    return;
  }
  struct stat now;
  if (lstat(self.file.fileSystemRepresentation, &now) ||
      !S_ISREG(now.st_mode) || now.st_ino != self.initial.st_ino ||
      now.st_dev != self.initial.st_dev ||
      now.st_size != self.initial.st_size ||
      now.st_mtimespec.tv_sec != self.initial.st_mtimespec.tv_sec ||
      now.st_mtimespec.tv_nsec != self.initial.st_mtimespec.tv_nsec) {
    [self problem:@"File changed or moved. Check HP Scans in Finder."];
    return;
  }
  NSString *saved = renameReviewed(self.file, base);
  if (!saved) {
    [self problem:@"Couldn’t rename this PDF. Check its name and folder "
                  @"permissions."];
    return;
  }
  [self.window close];
}
- (void)present:(NSString *)file {
  self.file = file;
  struct stat info;
  if (lstat(file.fileSystemRepresentation, &info) || !S_ISREG(info.st_mode))
    return;
  self.initial = info;
  PDFDocument *doc =
      [[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:file]];
  if (!doc.pageCount) {
    [NSWorkspace.sharedWorkspace
        activateFileViewerSelectingURLs:@[ [NSURL fileURLWithPath:file] ]];
    return;
  }
  if (!reviews)
    reviews = [NSMutableSet new];
  [reviews addObject:self];
  NSSize screen = NSScreen.mainScreen.visibleFrame.size;
  CGFloat h = MIN(900, screen.height - 68), w = MIN(1060, screen.width - 48),
          side = 338, x = w - side;
  NSWindow *window = [[NSWindow alloc]
      initWithContentRect:NSMakeRect(0, 0, w, h)
                styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                          NSWindowStyleMaskResizable |
                          NSWindowStyleMaskMiniaturizable
                  backing:NSBackingStoreBuffered
                    defer:NO];
  self.window = window;
  window.delegate = self;
  window.releasedWhenClosed = NO;
  window.contentMinSize = NSMakeSize(MIN(w, 764), MIN(h, 530));
  window.title = @"Review scan";
  NSView *v = window.contentView;
  NSView *rail = [[NSView alloc] initWithFrame:NSMakeRect(x, 0, side, h)];
  rail.autoresizingMask = NSViewMinXMargin | NSViewHeightSizable;
  [v addSubview:rail];
  NSBox *rule = [NSBox new];
  rule.boxType = NSBoxSeparator;
  rule.frame = NSMakeRect(x - 1, 0, 1, h);
  rule.autoresizingMask = NSViewMinXMargin | NSViewHeightSizable;
  [v addSubview:rule];
  NSTextField * (^text)(NSString *, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat,
                        NSFontWeight) =
      ^NSTextField *(NSString *s, CGFloat left, CGFloat top, CGFloat width,
                     CGFloat height, CGFloat size, NSFontWeight weight) {
        NSTextField *l = [NSTextField wrappingLabelWithString:s];
        l.frame = NSMakeRect(left, h - top - height, width, height);
        l.autoresizingMask = NSViewMinYMargin;
        l.font = [NSFont systemFontOfSize:size weight:weight];
        [rail addSubview:l];
        return l;
      };
  NSImageView *logo =
      [NSImageView imageViewWithImage:NSApp.applicationIconImage];
  logo.frame = NSMakeRect(16, h - 68, 52, 52);
  logo.autoresizingMask = NSViewMinYMargin;
  [rail addSubview:logo];
  text(@"Review scan", 74, 19, 234, 28, 21, NSFontWeightBold);
  text(@"Saved in HP Scans", 75, 46, 239, 21, 13, NSFontWeightMedium)
      .textColor = NSColor.systemTealColor;
  text(@"Check the pages and give your PDF a name, or keep the original.", 24,
       87, 292, 48, 14, NSFontWeightRegular)
      .textColor = NSColor.secondaryLabelColor;
  text(@"PDF name", 24, 151, 100, 22, 15, NSFontWeightSemibold);
  text(@"Optional", 124, 153, 180, 20, 13, NSFontWeightRegular).textColor =
      NSColor.secondaryLabelColor;
  NSString *original = file.lastPathComponent.stringByDeletingPathExtension;
  self.name = [NSTextField
      textFieldWithString:[original hasPrefix:@"HP Scan "] ? @"" : original];
  self.name.placeholderString = @"Document name";
  self.name.delegate = self;
  self.name.frame = NSMakeRect(21, h - 222, 253, 38);
  self.name.controlSize = NSControlSizeLarge;
  self.name.font = [NSFont systemFontOfSize:15];
  self.name.bezelStyle = NSTextFieldRoundedBezel;
  self.name.usesSingleLineMode = YES;
  self.name.autoresizingMask = NSViewMinYMargin;
  [self.name setAccessibilityLabel:@"PDF name, optional"];
  [rail addSubview:self.name];
  text(@".pdf", 281, 192, 48, 23, 15, NSFontWeightMedium).textColor =
      NSColor.secondaryLabelColor;
  self.message = text(@"", 24, 231, 290, 60, 13, NSFontWeightRegular);
  [self updateHint];
  NSBox *sep = [NSBox new];
  sep.boxType = NSBoxSeparator;
  sep.frame = NSMakeRect(24, h - 302, 290, 1);
  sep.autoresizingMask = NSViewMinYMargin;
  [rail addSubview:sep];
  self.saveButton = [NSButton buttonWithTitle:@"Save name and close"
                                       target:self
                                       action:@selector(finish:)];
  self.saveButton.controlSize = NSControlSizeLarge;
  self.saveButton.frame = NSMakeRect(17, h - 372, 304, 46);
  self.saveButton.autoresizingMask = NSViewMinYMargin;
  self.saveButton.bezelColor = [NSColor colorWithSRGBRed:0.01
                                                   green:0.43
                                                    blue:0.42
                                                   alpha:1];
  [rail addSubview:self.saveButton];
  text(@"Closing without saving leaves the original PDF in HP Scans.", 24, 391,
       290, 54, 13, NSFontWeightRegular)
      .textColor = NSColor.secondaryLabelColor;
  [window center];
  [NSApp activateIgnoringOtherApps:YES];
  [window makeKeyAndOrderFront:nil];
  [window makeFirstResponder:self.name];
  [self.name selectText:nil];
  [self refreshPage:nil];
}
@end
#endif
