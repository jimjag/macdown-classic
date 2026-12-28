//
//  MPFileTests.m
//  MacDown
//

#import <objc/runtime.h>
#import "MPDocumentTestCase.h"
#import "MPRenderer.h"
#import "NSDocumentController+Document.h"

@interface MPFileTests : MPDocumentTestCase
@end


@implementation MPFileTests

- (NSError *)save
{
    __block BOOL done = NO;
    __block NSError *result = nil;
    [self.document saveToURL:self.document.fileURL
                      ofType:self.document.fileType
            forSaveOperation:NSSaveOperation
           completionHandler:^(NSError *error) {
               result = error;
               done = YES;
           }];
    XCTAssertTrue([self waitFor:^BOOL{ return done; } timeout:5.0]);
    return result;
}


#pragma mark - Opening links to files

- (void)testSymbolicLinkOpensItsTarget
{
    NSURL *target = [self write:@"x" to:@"what?.md"];
    NSURL *link = [NSURL fileURLWithPath:
        [self.directory stringByAppendingPathComponent:@"link.md"]];
    [[NSFileManager defaultManager]
        createSymbolicLinkAtPath:link.path withDestinationPath:@"what?.md"
                           error:NULL];
    NSDocumentController *c = [NSDocumentController sharedDocumentController];
    __block NSDocument *opened = nil;
    [c openFileAtURL:link completionHandler:
        ^(NSDocument *document, BOOL wasOpen, NSError *error) {
            opened = document;
            XCTAssertNil(error);
        }];
    XCTAssertTrue([self waitFor:^BOOL{ return opened != nil; } timeout:5.0]);
    XCTAssertEqualObjects(opened.fileURL.path, target.path);
}


#pragma mark - Names and titles

- (void)testExportEscapesTitle
{
    NSURL *url = [self write:@"x" to:@"A & B <b>.md"];
    [self show:[[MPDocument alloc]
        initWithContentsOfURL:url ofType:@"net.daringfireball.markdown"
                        error:NULL]];
    NSString *html = [self.document.renderer HTMLForExportWithStyles:NO
                                                        highlighting:NO];
    XCTAssertTrue([html containsString:
        @"<title>A &amp; B &lt;b&gt;</title>"], @"%@", html);
}

- (void)testPresumedFileName
{
    [self setPreference:@YES forKey:@"htmlDetectFrontMatter"];
    NSDictionary *names = @{
        @"---\ntitle: Hello\n---\n\n# Other": @"Hello",
        @"---\ntitle: \"a/b: c\"\n---\n": @"a-b- c",
        @"---\nhello\n---\n\n# Heading": @"Heading",
        @"---\n- a\n- b\n---\n\n# Heading": @"Heading",
        @"---\nauthor: me\n---\n\n# Heading": @"Heading",
        @"---\ntitle:\n---\n\n# Heading": @"Heading",
    };
    [names enumerateKeysAndObjectsUsingBlock:
        ^(NSString *text, NSString *name, BOOL *stop) {
            [self openUntitled:text];
            XCTAssertNoThrow(self.document.presumedFileName, @"%@", text);
            @try {
                XCTAssertEqualObjects(self.document.presumedFileName, name);
            } @catch (NSException *exception) {}
        }];
}

- (void)testMissingLinkFromUntitledDocument
{
    [self setPreference:@YES forKey:@"createFileForLinkTarget"];
    __block int alerts = 0;
    Method method =
        class_getInstanceMethod([NSAlert class], @selector(runModal));
    IMP original = method_setImplementation(
        method, imp_implementationWithBlock(^NSModalResponse(id alert) {
            alerts++;
            return NSModalResponseOK;
        }));
    [self openUntitled:@"x"];
    NSURL *url = [NSURL fileURLWithPath:
        [self.directory stringByAppendingPathComponent:@"new.md"]];
    [self.document openOrCreateFileForUrl:url];
    method_setImplementation(method, original);
    XCTAssertEqual(alerts, 1);
    XCTAssertFalse([url checkResourceIsReachableAndReturnError:NULL]);
}


#pragma mark - Saving during composition

- (void)testSaveKeepsComposition
{
    [self setPreference:@YES forKey:@"editorEnsuresNewlineAtEndOfFile"];
    [self open:@"abc"];
    self.editor.selectedRange = NSMakeRange(3, 0);
    [self.editor setMarkedText:@"\u306b" selectedRange:NSMakeRange(1, 0)
              replacementRange:NSMakeRange(NSNotFound, 0)];
    XCTAssertNil([self save]);
    XCTAssertTrue(self.editor.hasMarkedText);
    XCTAssertEqualObjects(self.editor.string, @"abc\u306b");
    [self.editor unmarkText];
    XCTAssertNil([self save]);
    XCTAssertEqualObjects(self.editor.string, @"abc\u306b\n");
}

@end
