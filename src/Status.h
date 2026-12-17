#pragma once
#import <Foundation/Foundation.h>

// Only the current scanner state can arm the feeder. Jobs includes past
// failures.
static NSString *parseStatus(NSString *xml) {
  if (!xml.length || [xml containsString:@"<!DOCTYPE"])
    return nil;
  NSXMLDocument *doc = [[NSXMLDocument alloc]
      initWithXMLString:xml
                options:NSXMLNodeLoadExternalEntitiesNever
                  error:NULL];
  NSXMLElement *root = doc.rootElement;
  if (![root.localName isEqual:@"ScannerStatus"])
    return nil;

  NSString *state = nil, *adf = nil;
  NSMutableArray *values = [NSMutableArray array];
  for (NSXMLNode *node in root.children) {
    if (node.kind != NSXMLElementKind)
      continue;
    NSString *name = node.localName;
    if ([name isEqual:@"StateReasons"] || [name isEqual:@"AdfStateReasons"]) {
      for (NSXMLNode *reason in node.children)
        if (reason.kind == NSXMLElementKind &&
            ([reason.localName isEqual:@"StateReason"] ||
             [reason.localName isEqual:@"AdfStateReason"]))
          [values addObject:reason.stringValue ?: @""];
      continue;
    }
    if (![name isEqual:@"State"] && ![name isEqual:@"AdfState"] &&
        ![name isEqual:@"StateReason"] && ![name isEqual:@"AdfStateReason"])
      continue;
    NSString *value = [node.stringValue
        stringByTrimmingCharactersInSet:NSCharacterSet
                                            .whitespaceAndNewlineCharacterSet];
    if ([name isEqual:@"State"]) {
      if (state)
        return nil;
      state = value;
    } else if ([name isEqual:@"AdfState"]) {
      if (adf)
        return nil;
      adf = value;
    }
    [values addObject:value ?: @""];
  }

  NSString *flags = [[[values componentsJoinedByString:@" "].lowercaseString
      stringByReplacingOccurrencesOfString:@"-"
                                withString:@""]
      stringByReplacingOccurrencesOfString:@"_"
                                withString:@""];
  if ([flags containsString:@"jam"])
    return @"jam";
  if ([flags containsString:@"coveropen"] || [flags containsString:@"dooropen"])
    return @"cover";
  if ([flags containsString:@"multifeed"] ||
      [flags containsString:@"multiplefeed"] ||
      [flags containsString:@"multiplepage"] ||
      [flags containsString:@"doublefeed"])
    return @"multi";
  if ([flags containsString:@"stopped"] || [flags containsString:@"adferror"])
    return @"stopped";
  if (!state.length)
    return nil;
  if (![state isEqual:@"Idle"])
    return @"busy";
  if ([adf isEqual:@"ScannerAdfLoaded"])
    return @"loaded";
  if ([adf isEqual:@"ScannerAdfEmpty"])
    return @"empty";
  return @"busy";
}
