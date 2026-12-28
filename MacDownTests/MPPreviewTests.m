//
//  MPPreviewTests.m
//  MacDown
//

#import <netinet/in.h>
#import <objc/runtime.h>
#import <sys/resource.h>
#import <sys/socket.h>
#import "MPDocumentTestCase.h"
#import "NSString+Markdown.h"

@interface MPPreviewTests : MPDocumentTestCase
@property (strong) NSMutableArray *launched;
@property (strong) NSMutableArray *revealed;
@property (assign) IMP openURL;
@property (assign) IMP reveal;
@property (assign) int server;
@end


@implementation MPPreviewTests

- (void)setUp
{
    [super setUp];
    self.server = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in address = {
        .sin_len = sizeof(address), .sin_family = AF_INET,
        .sin_addr.s_addr = htonl(INADDR_LOOPBACK),
    };
    XCTAssertEqual(
        bind(self.server, (void *)&address, sizeof(address)), 0);
    XCTAssertEqual(listen(self.server, 16), 0);

    self.launched = [NSMutableArray array];
    self.revealed = [NSMutableArray array];
    NSMutableArray *launched = self.launched;
    NSMutableArray *revealed = self.revealed;
    self.openURL = method_setImplementation(
        [self workspaceMethod:@selector(openURL:)],
        imp_implementationWithBlock(^BOOL(id workspace, NSURL *url) {
            [launched addObject:url];
            return YES;
        }));
    self.reveal = method_setImplementation(
        [self workspaceMethod:@selector(activateFileViewerSelectingURLs:)],
        imp_implementationWithBlock(^(id workspace, NSArray *urls) {
            [revealed addObjectsFromArray:urls];
        }));
}

- (void)tearDown
{
    method_setImplementation(
        [self workspaceMethod:@selector(openURL:)], self.openURL);
    method_setImplementation(
        [self workspaceMethod:@selector(activateFileViewerSelectingURLs:)],
        self.reveal);
    [super tearDown];
    close(self.server);
}

- (Method)workspaceMethod:(SEL)selector
{
    return class_getInstanceMethod([NSWorkspace class], selector);
}

- (NSArray *)openPaths
{
    NSDocumentController *c = [NSDocumentController sharedDocumentController];
    return [c.documents valueForKeyPath:@"fileURL.path"];
}


#pragma mark - Links

- (void)testTextLinksOpenHere
{
    [self open:@"x"];
    for (NSString *name in @[@"b.md", @"c.markdown", @"d e.txt"])
    {
        NSURL *url = [self write:@"y" to:name];
        NSURL *link = [NSURL URLWithString:@"#part" relativeToURL:url];
        [self.document openOrCreateFileForUrl:link.absoluteURL];
        XCTAssertTrue([self waitFor:^BOOL{
            return [self.openPaths containsObject:url.path];
        } timeout:5.0], @"%@", name);
    }
    XCTAssertEqualObjects(self.launched, @[]);
    XCTAssertEqualObjects(self.revealed, @[]);
}

- (void)testOtherLocalLinksAreRevealed
{
    [self open:@"x"];
    NSFileManager *manager = [NSFileManager defaultManager];
    NSURL *app = [NSURL fileURLWithPath:
        [self.directory stringByAppendingPathComponent:@"Foo.app"]];
    NSURL *folder = [NSURL fileURLWithPath:
        [self.directory stringByAppendingPathComponent:@"notes.md"]];
    for (NSURL *url in @[app, folder])
        [manager createDirectoryAtURL:url withIntermediateDirectories:NO
                           attributes:nil error:NULL];
    NSURL *script = [self write:@"echo" to:@"run.command"];
    NSURL *alias = [NSURL fileURLWithPath:
        [self.directory stringByAppendingPathComponent:@"innocent.md"]];
    [manager createSymbolicLinkAtURL:alias withDestinationURL:script
                               error:NULL];

    NSArray *urls = @[
        app, folder, script, alias, [self write:@"echo" to:@"run.sh"],
        [self write:@"x" to:@"page.html"], [self write:@"x" to:@"plain"],
    ];
    NSUInteger count = self.openPaths.count;
    for (NSURL *url in urls)
        [self.document openOrCreateFileForUrl:url];
    [self wait:0.5];
    XCTAssertEqualObjects(self.launched, @[]);
    XCTAssertEqual(self.revealed.count, urls.count);
    XCTAssertEqual(self.openPaths.count, count);
}

- (NSURL *)writeAliasTo:(NSURL *)target named:(NSString *)name
{
    NSURL *url = [NSURL fileURLWithPath:
        [self.directory stringByAppendingPathComponent:name]];
    NSURLBookmarkCreationOptions options =
        NSURLBookmarkCreationSuitableForBookmarkFile;
    NSData *data = [target bookmarkDataWithOptions:options
                    includingResourceValuesForKeys:nil relativeToURL:nil
                                             error:NULL];
    XCTAssertTrue([NSURL writeBookmarkData:data toURL:url
                                   options:options error:NULL]);
    return url;
}

- (void)testFinderAliasesAreResolved
{
    [self open:@"x"];
    NSURL *text = [self write:@"y" to:@"b.md"];
    NSURL *script = [self write:@"echo" to:@"run.command"];
    [self.document openOrCreateFileForUrl:
        [self writeAliasTo:text named:@"text.md"]];
    XCTAssertTrue([self waitFor:^BOOL{
        return [self.openPaths containsObject:text.path];
    } timeout:5.0]);
    [self.document openOrCreateFileForUrl:
        [self writeAliasTo:script named:@"script.md"]];
    XCTAssertEqualObjects([self.revealed valueForKey:@"path"],
                          @[script.path]);
    XCTAssertEqualObjects(self.launched, @[]);
}

- (void)testWebAndMailLinksOpenOutside
{
    [self open:@"x"];
    NSArray *urls = @[
        [NSURL URLWithString:@"https://example.com/a.md"],
        [NSURL URLWithString:@"mailto:a@example.com"],
    ];
    for (NSURL *url in urls)
        [self.document openOrCreateFileForUrl:url];
    XCTAssertEqualObjects(self.launched, urls);
    XCTAssertEqualObjects(self.revealed, @[]);
}


#pragma mark - Rendering

- (void)testTableOfContentsKeepsHeadings
{
    [self setPreference:@YES forKey:@"htmlRendersTOC"];
    [self open:@"[TOC]\n\n# Cost $10 and $2\n\n# C:\\temp\n"];
    XCTAssertTrue([self waitForPreview:@"Cost"]);
    NSString *items = [self.document.preview
        stringByEvaluatingJavaScriptFromString:
            @"[].map.call(document.querySelectorAll('.toc a'),"
            @"function (a) { return a.textContent; }).join('|')"];
    XCTAssertEqualObjects(items, @"Cost $10 and $2|C:\\temp");
}

- (void)testScrollAnchorsMatchPreview
{
    [self setPreference:@YES forKey:@"extensionFencedCode"];
    [self setPreference:@YES forKey:@"htmlDetectFrontMatter"];
    [self setPreference:@YES forKey:@"editorSyncScrolling"];
    NSMutableString *filler = [NSMutableString string];
    for (int i = 0; i < 300; i++)
        [filler appendFormat:@"\n\nline %d", i];

    NSDictionary *cases = @{
        @"# A\n\n```sh\n# one\n# two\n```\n\nB\n===\n\nC\n---\n\n#D": @4,
        @"---\ntitle: x\n# note\n---\n\n# A\n---\n\n***\n\n## B": @2,
        @"~~~\n# x\n```\n~~~\n\n# A\n\n    # code\n\n> # quoted": @1,
        @"<h1>raw</h1>\n\n<!--\n# x\n-->\n\n# A\n\n- # item\n\n# B": @2,
        @"a ![](x.png)\n\n![](y.png)\n\n# A": @2,
        // A fence cannot start inside a paragraph.
        @"text\n```\n# A\n```\n\n# B": @1,
        @"![](x.png)\n# A\n\n![](y.png)\n---\n\n![](z.png)\n> q": @4,
        @"- a\n- b\n---\n\n- c\n\n- d\n===\n\n# A": @3,
        @"![](x.png)\nTitle\n===\n\n# A": @3,
        @"![a][r]\n\n ![](x_(1).png)\n\n<img src=\"x\">\n\n# A\n\n[r]: x.png": @4,
        @"[a]: http://x.y\n---\n\na | b\n--- | ---\n1 | 2\n---\n\n# A": @1,
        @"![a][none]\n\n![R][]\n\n# A\n\n[r]: x.png": @2,
        @"<div>\n\n# x\n\n</div>\n\n# A": @1,
        // A link definition acts as a blank line.
        @"![](x.png)\n[r]: x.png\n\n# A": @2,
        @"![](x.png)\n[r]:\n  x.png\n  'title'\ntext\n\n# A": @2,
        @"![a][r]\r\r[r]:\r  x.png\r\r# A\r": @2,
        @"![](x.png)\n[r]: not a definition\n\n# A": @1,
        @"![](x.png)\n[r]: x\"y z\"\n\n# A": @1,
        @"text\n[r]: x.png \"title\"\n---\n\n# A": @1,
        @"- a\n[r]: x.png\n# A": @1,
        @"[r]: not a definition\n---\n\n# A": @2,
    };
    [cases enumerateKeysAndObjectsUsingBlock:
        ^(NSString *text, NSNumber *count, BOOL *stop) {
            [self open:[text stringByAppendingString:filler]];
            XCTAssertTrue([self waitForPreview:@"line 299"]);
            [self.document updateHeaderLocations];
            XCTAssertEqual(self.document.webViewHeaderLocations.count,
                           count.unsignedIntegerValue, @"%@", text);
            XCTAssertEqual(self.document.editorHeaderLocations.count,
                           count.unsignedIntegerValue, @"%@", text);
        }];
}

- (void)testScrollAnchorsAreOnHeadings
{
    NSDictionary *cases = @{
        @"# A\n\nB\n===\n\nC\n---\n": @[@"# A", @"B", @"C"],
        @"text\nB\n===\n": @[@"B"],
        @"A\r\n===\r\n\r\ntext\r\nB\r\n---": @[@"A", @"B"],
        @"- a\n- b\n---\n": @[@"- b"],
        @"===\n\n# A": @[@"===", @"# A"],
        @"text\n[r]: x.png\n===\n": @[@"==="],
        @"[r]: x.png\r(title)\r===": @[@"==="],
    };
    [cases enumerateKeysAndObjectsUsingBlock:
        ^(NSString *text, NSArray *expected, BOOL *stop) {
            NSMutableArray *lines = [NSMutableArray array];
            for (NSValue *anchor in [text scrollAnchorsFrom:0
                                             withFencedCode:YES])
                [lines addObject:[text substringWithRange:anchor.rangeValue]];
            XCTAssertEqualObjects(lines, expected, @"%@", text);
        }];
}


#pragma mark - Slow resources

/** Open a document with an image from a server that never answers. */
- (void)openWithHangingImage
{
    struct sockaddr_in address;
    socklen_t length = sizeof(address);
    getsockname(self.server, (void *)&address, &length);
    [self open:[NSString stringWithFormat:
        @"first ![](http://127.0.0.1:%d/a.png)", ntohs(address.sin_port)]];
    XCTAssertTrue([self waitForPreview:@"first"]);
    XCTAssertTrue(self.document.preview.loading);
}

- (void)testCloseWhilePreviewLoads
{
    // The document can outlive its views, so its load timer must do nothing.
    NSMutableArray *documents = [NSMutableArray array];
    for (int i = 0; i < 5; i++)
    {
        @autoreleasepool {
            [self openWithHangingImage];
            XCTAssertTrue(self.document.alreadyRenderingInWeb);
            [documents addObject:self.document];
            [self.document close];
            self.document = nil;
        }
    }
    [self wait:1.5];
    for (MPDocument *document in documents)
        XCTAssertTrue(document.alreadyRenderingInWeb);
}

- (void)testCloseDisconnectsRenderer
{
    // A queued render keeps the renderer after the document closes.
    [self open:@"x"];
    MPRenderer *renderer = self.document.renderer;
    [self.editor insertText:@"y" replacementRange:NSMakeRange(0, 0)];
    [self.document close];
    XCTAssertNil(renderer.dataSource);
    XCTAssertNil(renderer.delegate);
    [self wait:0.5];
}

- (void)testPreviewUpdatesWhileImageHangs
{
    [self openWithHangingImage];
    struct rusage before, after;
    getrusage(RUSAGE_SELF, &before);
    for (NSString *word in @[@"second ", @"third "])
    {
        [self.editor insertText:word replacementRange:NSMakeRange(0, 0)];
        XCTAssertTrue([self waitForPreview:word], @"%@", word);
    }
    [self wait:2.0];
    getrusage(RUSAGE_SELF, &after);
    long seconds = after.ru_utime.tv_sec + after.ru_stime.tv_sec
        - before.ru_utime.tv_sec - before.ru_stime.tv_sec;
    XCTAssertLessThan(seconds, 2);
}

- (BOOL)waitForPreview:(NSString *)text
{
    return [self waitFor:^BOOL{
        return [[self.document.preview stringByEvaluatingJavaScriptFromString:
            @"document.body.innerText"] containsString:text];
    } timeout:5.0];
}

@end
