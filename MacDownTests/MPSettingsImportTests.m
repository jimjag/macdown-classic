//
//  MPSettingsImportTests.m
//  MacDown
//

#import <XCTest/XCTest.h>
#import "MPSettingsImport.h"

@interface MPSettingsImportTests : XCTestCase
@property (copy) NSString *source;
@property (copy) NSString *target;
@property (copy) NSString *root;
@end


@implementation MPSettingsImportTests

- (void)setUp
{
    [super setUp];
    self.root = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [NSUUID UUID].UUIDString];
    self.source = [self.root stringByAppendingPathComponent:@"old"];
    self.target = [self.root stringByAppendingPathComponent:@"new"];
}

- (void)tearDown
{
    [[NSFileManager defaultManager] removeItemAtPath:self.root error:NULL];
    [super tearDown];
}

- (void)write:(NSString *)content to:(NSString *)path in:(NSString *)directory
{
    path = [directory stringByAppendingPathComponent:path];
    [[NSFileManager defaultManager]
              createDirectoryAtPath:path.stringByDeletingLastPathComponent
        withIntermediateDirectories:YES attributes:nil error:NULL];
    XCTAssertTrue([content writeToFile:path atomically:YES
                              encoding:NSUTF8StringEncoding error:NULL]);
}

- (NSString *)read:(NSString *)path
{
    path = [self.target stringByAppendingPathComponent:path];
    return [NSString stringWithContentsOfFile:path
                                     encoding:NSUTF8StringEncoding error:NULL];
}


#pragma mark - Preferences

- (void)testImportablePreferences
{
    NSDictionary *wanted = @{
        @"editorStyleName": @"Mou Night",
        @"supressesUntitledDocumentOnLaunch": @YES,
        @"NSWindow Frame Untitled": @"0 0 100 100",
    };
    NSMutableDictionary *old = [wanted mutableCopy];
    [old addEntriesFromDictionary:@{
        @"firstVersionInstalled": @"1008.4",
        @"latestVersionInstalled": @"1008.4",
        @"filesToOpenOnNextLaunch": @[@"/tmp/a.md"],
        @"pipedContentFileToOpenOnNextLaunch": @"/tmp/b.txt",
        @"updateIncludesPreReleases": @YES,
        @"SUEnableAutomaticChecks": @YES,
        @"SULastCheckTime": [NSDate date],
        @"NSWindow Frame SUStatusFrame": @"0 0 1 1",
    }];
    XCTAssertEqualObjects(MPImportablePreferences(old), wanted);
}

- (void)testNothingToImport
{
    XCTAssertNil(MPImportablePreferences(nil));
    XCTAssertNil(MPImportablePreferences(@{}));
    // The shell utility can write this before the app ever runs.
    XCTAssertNil(MPImportablePreferences(
        @{@"filesToOpenOnNextLaunch": @[@"/tmp/a.md"]}));
}

- (void)testImportPreferencesLeavesSourceAlone
{
    NSString *from = [@"mp-import-from-" stringByAppendingString:
        [NSUUID UUID].UUIDString];
    NSString *to = [@"mp-import-to-" stringByAppendingString:
        [NSUUID UUID].UUIDString];
    NSUserDefaults *standard = [NSUserDefaults standardUserDefaults];
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:to];
    NSDictionary *old =
        @{@"firstVersionInstalled": @"1", @"htmlStyleName": @"Clearness"};

    XCTAssertFalse(MPImportPreferences(from, defaults));
    XCTAssertNil([standard persistentDomainForName:to]);

    [standard setPersistentDomain:old forName:from];
    XCTAssertTrue(MPImportPreferences(from, defaults));
    XCTAssertEqualObjects(
        [standard persistentDomainForName:to], @{@"htmlStyleName": @"Clearness"});
    XCTAssertEqualObjects([standard persistentDomainForName:from], old);

    [standard removePersistentDomainForName:from];
    [standard removePersistentDomainForName:to];
}


#pragma mark - Styles and themes

- (void)testImportDataFiles
{
    NSFileManager *manager = [NSFileManager defaultManager];
    [self write:@"mine" to:@"Styles/Mine.css" in:self.source];
    [self write:@"old" to:@"Styles/GitHub2.css" in:self.source];
    [self write:@"" to:@"Styles/GitHub-2017.css" in:self.source];
    [self write:@"x" to:@"Styles/.DS_Store" in:self.source];
    [self write:@"font" to:@"Styles/fonts/a.woff" in:self.source];
    [self write:@"theme" to:@"Themes/Mine.style" in:self.source];
    [self write:@"linked" to:@"elsewhere.style" in:self.root];
    XCTAssertTrue([manager
        createSymbolicLinkAtPath:
            [self.source stringByAppendingPathComponent:@"Themes/Link.style"]
             withDestinationPath:
            [self.root stringByAppendingPathComponent:@"elsewhere.style"]
                           error:NULL]);
    [self write:@"new" to:@"Styles/GitHub2.css" in:self.target];
    [self write:@"new" to:@"Themes/Tomorrow.style" in:self.target];
    NSArray *before = [manager subpathsOfDirectoryAtPath:self.source
                                                   error:NULL];

    MPImportDataFiles(self.source, self.target);

    XCTAssertEqualObjects([self read:@"Styles/Mine.css"], @"mine");
    XCTAssertEqualObjects([self read:@"Styles/GitHub2.css"], @"new");
    XCTAssertNil([self read:@"Styles/GitHub-2017.css"]);
    XCTAssertNil([self read:@"Styles/.DS_Store"]);
    XCTAssertEqualObjects([self read:@"Styles/fonts/a.woff"], @"font");
    XCTAssertEqualObjects([self read:@"Themes/Mine.style"], @"theme");
    XCTAssertEqualObjects([self read:@"Themes/Link.style"], @"linked");
    XCTAssertEqualObjects([self read:@"Themes/Tomorrow.style"], @"new");
    XCTAssertEqualObjects(
        [manager subpathsOfDirectoryAtPath:self.source error:NULL], before);
}

- (void)testImportDataFilesWithoutSource
{
    [self write:@"new" to:@"Styles/GitHub2.css" in:self.target];
    MPImportDataFiles(self.source, self.target);
    XCTAssertEqualObjects([self read:@"Styles/GitHub2.css"], @"new");
    XCTAssertEqual([[NSFileManager defaultManager]
        subpathsOfDirectoryAtPath:self.target error:NULL].count, 2);
}

@end
