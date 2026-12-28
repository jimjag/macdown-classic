//
//  MPFileTests.m
//  MacDown
//

#import <objc/runtime.h>
#import "MPDocumentTestCase.h"
#import "MPRenderer.h"
#import "MPTextFormat.h"
#import "NSDocumentController+Document.h"

@interface MPFileTests : MPDocumentTestCase
@end


@implementation MPFileTests

- (NSURL *)writeData:(NSData *)data to:(NSString *)name
{
    NSURL *url = [NSURL fileURLWithPath:
        [self.directory stringByAppendingPathComponent:name]];
    XCTAssertTrue([data writeToURL:url atomically:YES]);
    return url;
}

- (NSData *)bytes:(const char *)bytes
{
    return [NSData dataWithBytes:bytes length:strlen(bytes)];
}

- (void)shell:(NSString *)command
{
    NSTask *task = [[NSTask alloc] init];
    task.launchPath = @"/bin/sh";
    task.currentDirectoryPath = self.directory;
    task.environment = @{@"F": self.document.fileURL.path};
    task.arguments = @[@"-c", command];
    [task launch];
    [task waitUntilExit];
    XCTAssertEqual(task.terminationStatus, 0, @"%@", command);
}

- (BOOL)waitForEditor:(NSString *)text
{
    return [self waitFor:^BOOL{
        return [self.editor.string isEqualToString:text];
    } timeout:5.0];
}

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


#pragma mark - Changes by other programs

- (void)testOutsideChangesAreLoaded
{
    [self open:@"one\ntwo"];
    self.editor.selectedRange = NSMakeRange(5, 1);
    [self shell:@"printf 'ONE\\nTWO' > \"$F\""];
    XCTAssertTrue([self waitForEditor:@"ONE\nTWO"]);
    XCTAssertTrue(NSEqualRanges(self.editor.selectedRange, NSMakeRange(5, 1)));

    [self shell:@"printf three > new; mv new \"$F\""];
    XCTAssertTrue([self waitForEditor:@"three"]);
    XCTAssertTrue(NSEqualRanges(self.editor.selectedRange, NSMakeRange(5, 0)));

    [self shell:@"rm \"$F\"; sleep 0.5; printf four > \"$F\""];
    XCTAssertTrue([self waitForEditor:@"four"]);
    [self shell:@"printf five > \"$F\""];
    XCTAssertTrue([self waitForEditor:@"five"]);
    XCTAssertFalse(self.document.isDocumentEdited);
    XCTAssertNil([self save]);
}

- (void)testOutsideChangeKeepsUnsavedEdits
{
    [self open:@"one"];
    [self.editor insertText:@"mine " replacementRange:NSMakeRange(0, 0)];
    [self.document updateChangeCount:NSChangeDone];
    [self shell:@"printf theirs > \"$F\""];
    [self wait:1.0];
    XCTAssertEqualObjects(self.editor.string, @"mine one");
    XCTAssertNotNil([self save]);
    NSWindow *window = self.document.windowForSheet;
    if (window.attachedSheet)
        [window endSheet:window.attachedSheet];
    XCTAssertEqualObjects(
        [NSString stringWithContentsOfURL:self.document.fileURL
                                 encoding:NSUTF8StringEncoding error:NULL],
        @"theirs");
}

- (void)testOutsideChangeKeepsTextThatLooksSaved
{
    // Text can change without marking the document as edited.
    [self open:@"one"];
    [self.editor insertText:@"a" replacementRange:NSMakeRange(0, 0)];
    XCTAssertNil([self save]);
    [self.editor insertText:@"bc" replacementRange:NSMakeRange(1, 0)];
    XCTAssertFalse(self.document.isDocumentEdited);
    [self shell:@"printf theirs > \"$F\""];
    [self wait:1.0];
    XCTAssertEqualObjects(self.editor.string, @"abcone");
}

- (void)testEmptiedFileKeepsText
{
    // The other program is probably still writing.
    [self open:@"one"];
    [self shell:@": > \"$F\""];
    [[NSNotificationCenter defaultCenter]
        postNotificationName:NSApplicationDidBecomeActiveNotification
                      object:NSApp];
    [self wait:1.0];
    XCTAssertEqualObjects(self.editor.string, @"one");
    [self shell:@"printf two > \"$F\""];
    XCTAssertTrue([self waitForEditor:@"two"]);
}

- (void)testOwnSavesDoNotReload
{
    [self open:@"one"];
    for (int i = 0; i < 3; i++)
    {
        [self.editor insertText:@"x" replacementRange:NSMakeRange(0, 0)];
        self.editor.selectedRange = NSMakeRange(1, 0);
        XCTAssertNil([self save]);
        [self wait:0.5];
        XCTAssertTrue(self.editor.undoManager.canUndo);
        XCTAssertTrue(
            NSEqualRanges(self.editor.selectedRange, NSMakeRange(1, 0)));
    }
    XCTAssertEqualObjects(self.editor.string, @"xxxone");
    [self shell:@"printf after > \"$F\""];
    XCTAssertTrue([self waitForEditor:@"after"]);
}

- (void)testTouchedFileCanBeSaved
{
    [self open:@"one"];
    [self shell:@"sleep 1; printf one > \"$F\""];
    [self wait:1.0];
    [self.editor insertText:@"x" replacementRange:NSMakeRange(0, 0)];
    XCTAssertNil([self save]);
}


#pragma mark - Encodings

- (void)testEncodingsRoundTrip
{
    NSString *text = @"# Caf\u00e9\n\nna\u00efve r\u00e9sum\u00e9, d\u00e9j\u00e0 vu";
    NSData *(^encoded)(NSString *, const char *, size_t, NSStringEncoding) =
        ^(NSString *string, const char *bom, size_t length,
          NSStringEncoding encoding) {
            NSMutableData *data = [NSMutableData dataWithBytes:bom
                                                        length:length];
            [data appendData:[string dataUsingEncoding:encoding]];
            return data;
        };
    NSDictionary *files = @{
        @"utf8": encoded(text, "", 0, NSUTF8StringEncoding),
        @"utf8-bom": encoded(text, "\xef\xbb\xbf", 3, NSUTF8StringEncoding),
        @"latin1": encoded(text, "", 0, NSISOLatin1StringEncoding),
        @"utf16le": encoded(
            text, "\xff\xfe", 2, NSUTF16LittleEndianStringEncoding),
        @"utf16be": encoded(
            text, "\xfe\xff", 2, NSUTF16BigEndianStringEncoding),
        @"utf32be": encoded(
            text, "\0\0\xfe\xff", 4, NSUTF32BigEndianStringEncoding),
        @"utf32le": encoded(
            text, "\xff\xfe\0\0", 4, NSUTF32LittleEndianStringEncoding),
    };
    for (NSString *name in files)
    {
        NSURL *url = [self writeData:files[name] to:
            [name stringByAppendingPathExtension:@"md"]];
        NSError *error = nil;
        MPDocument *document = [[MPDocument alloc]
            initWithContentsOfURL:url ofType:@"net.daringfireball.markdown"
                            error:&error];
        XCTAssertNotNil(document, @"%@ %@", name, error);
        if (!document)
            continue;
        [self show:document];
        XCTAssertTrue([self waitForEditor:text], @"%@", name);
        XCTAssertEqualObjects(
            [document dataOfType:document.fileType error:NULL], files[name],
            @"%@", name);
        [self.editor insertText:@"!" replacementRange:NSMakeRange(0, 0)];
        XCTAssertNil([self save]);
        NSData *saved = [NSData dataWithContentsOfURL:url];
        NSUInteger extra = saved.length - [files[name] length];
        XCTAssertTrue(extra == 1 || extra == 2 || extra == 4, @"%@", name);
        [document close];
    }
}

- (void)testShiftJISRoundTrips
{
    NSString *text = @"# \u65e5\u672c\u8a9e\u306e\u6587\u66f8\n\n"
        @"\u3053\u308c\u306f\u30c6\u30b9\u30c8\u3067\u3059\u3002"
        @"\u6f22\u5b57\u3068\u304b\u306a\u3092\u542b\u307f\u307e\u3059\u3002";
    NSData *data = [text dataUsingEncoding:NSShiftJISStringEncoding];
    MPDocument *document = [[MPDocument alloc]
        initWithContentsOfURL:[self writeData:data to:@"sjis.md"]
                       ofType:@"net.daringfireball.markdown" error:NULL];
    XCTAssertNotNil(document);
    if (!document)
        return;
    [self show:document];
    XCTAssertTrue([self waitForEditor:text]);
    XCTAssertEqualObjects(
        [document dataOfType:document.fileType error:NULL], data);
}

- (void)testUnencodableTextIsSavedAsUTF8
{
    NSURL *url = [self writeData:[self bytes:"caf\xe9 cr\xe8me br\xfbl\xe9\x65"]
                              to:@"latin.md"];
    MPDocument *document = [[MPDocument alloc]
        initWithContentsOfURL:url ofType:@"net.daringfireball.markdown"
                        error:NULL];
    XCTAssertNotNil(document);
    if (!document)
        return;
    [self show:document];
    XCTAssertTrue([self waitForEditor:@"caf\u00e9 cr\u00e8me br\u00fbl\u00e9e"]);
    [self.editor insertText:@"\U0001F600 " replacementRange:NSMakeRange(0, 0)];
    XCTAssertNil([self save]);
    XCTAssertEqualObjects(
        [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding
                                    error:NULL],
        @"\U0001F600 caf\u00e9 cr\u00e8me br\u00fbl\u00e9e");
}

- (void)testApproximatedTextIsSavedAsUTF8
{
    // These characters turn into similar ones in Shift JIS.
    NSString *text = @"\u65e5\u672c\u8a9e\u306e\u6587\u66f8\u3067\u3059\u3002";
    for (NSString *typed in @[@"\u2014", @"\u00a3", @"\u301c"])
    {
        MPTextFormat *format = nil;
        [MPTextFormat stringWithData:
            [text dataUsingEncoding:NSShiftJISStringEncoding] format:&format];
        XCTAssertNotNil([format dataWithString:text]);
        XCTAssertNil([format dataWithString:
            [text stringByAppendingString:typed]], @"%@", typed);
    }
}

- (void)testDamagedUTF8IsRefused
{
    NSMutableData *data = [[@"T\u00edtulo, a\u00f1o, caf\u00e9"
        dataUsingEncoding:NSUTF8StringEncoding] mutableCopy];
    [data appendBytes:"\xe9 x" length:3];
    XCTAssertNil([MPTextFormat stringWithData:data format:NULL]);
}

- (void)testDoubleMarkIsKept
{
    NSData *data = [self bytes:"\xef\xbb\xbf\xef\xbb\xbfhi"];
    MPTextFormat *format = nil;
    NSString *string = [MPTextFormat stringWithData:data format:&format];
    XCTAssertEqualObjects(string, @"hi");
    XCTAssertEqualObjects([format dataWithString:string], data);
}

- (void)testBinaryFileIsRefusedWithReason
{
    NSData *data = [NSData dataWithBytes:"\xff\xd8\xff\xe0\0\x10JFIF\0\1"
                                  length:12];
    NSError *error = nil;
    XCTAssertNil([[MPDocument alloc]
        initWithContentsOfURL:[self writeData:data to:@"a.md"]
                       ofType:@"net.daringfireball.markdown" error:&error]);
    XCTAssertEqual(error.code, NSFileReadCorruptFileError);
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
