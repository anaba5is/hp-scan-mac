#pragma once
#import <Foundation/Foundation.h>
#include <errno.h>
#include <unistd.h>

// Empty means use the timestamp. Nil means ask for a correction before feeding.
static NSString *scanName(NSString *input) {
  NSCharacterSet *spaces = NSCharacterSet.whitespaceAndNewlineCharacterSet;
  NSString *s = [input stringByTrimmingCharactersInSet:spaces];
  if (!s.length)
    return @"";
  while ([s.lowercaseString hasSuffix:@".pdf"])
    s = [[s substringToIndex:s.length - 4]
        stringByTrimmingCharactersInSet:spaces];
  if (!s.length || [s hasPrefix:@"."] || [s containsString:@"/"] ||
      [s containsString:@":"] ||
      [s rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location !=
          NSNotFound ||
      [s lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 200)
    return nil;
  return s;
}
static NSString *timestampName(void) {
  NSDateFormatter *f = [NSDateFormatter new];
  f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
  f.dateFormat = @"yyyy-MM-dd_HH-mm-ss";
  return [@"HP Scan " stringByAppendingString:[f stringFromDate:NSDate.date]];
}
// Publish only completed downloads. link() fails atomically if the name exists.
static NSString *publishPDF(NSString *tmp, NSString *folder, NSString *base) {
  if (!base.length)
    base = timestampName();
  for (int n = 1; n <= 10000; n++) {
    NSString *name = n == 1 ? [base stringByAppendingString:@".pdf"]
                            : [NSString stringWithFormat:@"%@ %d.pdf", base, n];
    NSString *path = [folder stringByAppendingPathComponent:name];
    if (link(tmp.fileSystemRepresentation, path.fileSystemRepresentation) ==
        0) {
      unlink(tmp.fileSystemRepresentation);
      return path;
    }
    if (errno != EEXIST)
      break;
  }
  return nil;
}
