#import "Status.h"
#include <assert.h>

static void expect(NSString *body, NSString *wanted) {
  NSString *xml =
      [NSString stringWithFormat:@"<s:ScannerStatus xmlns:s='urn:s' "
                                 @"xmlns:p='urn:p'>%@</s:ScannerStatus>",
                                 body];
  NSString *got = parseStatus(xml);
  assert(got == wanted || [got isEqual:wanted]);
}
int main(void) {
  @autoreleasepool {
    expect(@"<p:State> Idle </p:State><s:AdfState>ScannerAdfLoaded</s:AdfState>"
           @"<s:Jobs><p:State>Stopped</p:State><s:AdfState>ScannerAdfJam</"
           @"s:AdfState></s:Jobs>",
           @"loaded");
    expect(@"<State>Idle</State><AdfState>ScannerAdfEmpty</AdfState>",
           @"empty");
    expect(@"<State>Processing</State><AdfState>ScannerAdfLoaded</AdfState>",
           @"busy");
    expect(@"<State>Stopped</State><AdfState>ScannerAdfJam</AdfState>", @"jam");
    expect(@"<State>Stopped</State><AdfState>ScannerAdfCoverOpen</AdfState>",
           @"cover");
    expect(@"<State>Stopped</State>", @"stopped");
    expect(@"<State>Idle</State><AdfState>ScannerAdfLoaded</AdfState>"
           @"<StateReasons><StateReason>media-jam</StateReason></StateReasons>",
           @"jam");
    expect(@"<State>Stopped</State><AdfState>ScannerAdfMultiFeed</AdfState>",
           @"multi");
    expect(@"<Jobs><State>Idle</State><AdfState>ScannerAdfLoaded</AdfState></"
           @"Jobs>",
           nil);
    expect(@"<State>Idle</State><State>Idle</State>", nil);
    assert(!parseStatus(nil));
    assert(!parseStatus(@"<other/>"));
    assert(!parseStatus(
        @"<!DOCTYPE "
        @"ScannerStatus><ScannerStatus><State>Idle</State></ScannerStatus>"));
    NSLog(@"Status parser tests passed");
  }
  return 0;
}
