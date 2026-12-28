//
//  MPIdentityTests.m
//  MacDown
//

#import <XCTest/XCTest.h>
#import "MPGlobals.h"
#import "MPUtilities.h"

@interface MPIdentityTests : XCTestCase
@end


@implementation MPIdentityTests

- (void)testBundleMatchesGlobals
{
    NSBundle *bundle = [NSBundle mainBundle];
    XCTAssertEqualObjects(kMPApplicationName, @"MacDown Classic");
    XCTAssertEqualObjects(
        bundle.infoDictionary[@"CFBundleName"], kMPApplicationName);
    XCTAssertEqualObjects(
        bundle.bundleIdentifier, kMPApplicationBundleIdentifier);
    XCTAssertEqualObjects(
        kMPApplicationSuiteName, @"io.github.jimjag.macdown-classic");
}

- (void)testDataDirectory
{
    XCTAssertEqualObjects(
        MPDataDirectory(nil).lastPathComponent, @"MacDown Classic");
}

- (void)testURLScheme
{
    NSArray *types =
        [NSBundle mainBundle].infoDictionary[@"CFBundleURLTypes"];
    XCTAssertEqualObjects(
        [types valueForKeyPath:@"@unionOfArrays.CFBundleURLSchemes"],
        @[@"x-macdown-classic"]);
}

- (void)testCommandLineUtilityIsBundled
{
    XCTAssertEqualObjects(kMPCommandName, @"macdown-classic");
    XCTAssertEqualObjects(
        MPCommandInstallationPath.lastPathComponent, kMPCommandName);
    NSString *path = [[NSBundle mainBundle].sharedSupportPath
        stringByAppendingPathComponent:
            [@"bin" stringByAppendingPathComponent:kMPCommandName]];
    XCTAssertTrue(
        [[NSFileManager defaultManager] isExecutableFileAtPath:path]);
}

- (void)testNoUpdater
{
    for (NSString *key in [NSBundle mainBundle].infoDictionary)
        XCTAssertFalse([key hasPrefix:@"SU"], @"%@", key);
    XCTAssertNil(NSClassFromString(@"SUUpdater"));
}

@end
