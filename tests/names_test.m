#import "Names.h"
#define TEST_RENAME
#import "Review.h"
#include <assert.h>
int main() {
  @autoreleasepool {
    assert([scanName(@"   ") isEqual:@""]);
    assert([scanName(@"  Car insurance.PDF ") isEqual:@"Car insurance"]);
    assert([scanName(@"April.pdf.pdf") isEqual:@"April"]);
    assert([scanName(@"Café 2026") isEqual:@"Café 2026"]);
    assert(!scanName(@"../file") && !scanName(@"a:b") &&
           !scanName(@".hidden") && !scanName(@".pdf"));
    assert(!scanName([@"a" stringByPaddingToLength:240
                                        withString:@"a"
                                   startingAtIndex:0]));
    NSString *dir = NSFileManager.defaultManager.currentDirectoryPath;
    for (int n = 1; n <= 3; n++) {
      NSString *tmp = [dir stringByAppendingPathComponent:@"sample.part"];
      assert([[@(n) stringValue] writeToFile:tmp
                                  atomically:YES
                                    encoding:NSUTF8StringEncoding
                                       error:nil]);
      NSString *saved = publishPDF(tmp, dir, n == 3 ? @"" : @"Insurance");
      assert(saved && [saved hasSuffix:@".pdf"]);
      if (n == 2)
        assert([saved.lastPathComponent isEqual:@"Insurance 2.pdf"]);
      if (n == 3)
        assert([saved.lastPathComponent hasPrefix:@"HP Scan "]);
    }
    assert([[NSString stringWithContentsOfFile:@"Insurance.pdf"
                                      encoding:NSUTF8StringEncoding
                                         error:nil] isEqual:@"1"]);
    NSString *source = [dir stringByAppendingPathComponent:@"Insurance 2.pdf"];
    assert(!renameReviewed(source, @"../escape"));
    assert(!renameReviewed(source, @""));
    assert([renameReviewed(source, @"Insurance 2") isEqual:source]);
    NSString *renamed = renameReviewed(source, @"Notes");
    assert([renamed.lastPathComponent isEqual:@"Notes.pdf"]);
    NSString *duplicate = renameReviewed(renamed, @"Insurance");
    assert([duplicate.lastPathComponent isEqual:@"Insurance 2.pdf"]);
    assert([[NSString stringWithContentsOfFile:@"Insurance.pdf"
                                      encoding:NSUTF8StringEncoding
                                         error:nil] isEqual:@"1"]);
    NSLog(@"Filename and duplicate checks passed");
  }
}
