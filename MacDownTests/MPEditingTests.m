//
//  MPEditingTests.m
//  MacDown
//

#import "MPDocumentTestCase.h"

@interface MPDraggingInfo : NSObject
@property (strong) NSPasteboard *draggingPasteboard;
@property (assign) NSDragOperation draggingSourceOperationMask;
@property (assign) NSPoint draggingLocation;
@property (assign) NSInteger draggingSequenceNumber;
@property (strong) id draggingSource;
@property (strong) NSWindow *draggingDestinationWindow;
@property (assign) BOOL animatesToDestination;
@property (assign) NSInteger numberOfValidItemsForDrop;
@property (assign) NSDraggingFormation draggingFormation;
@end

@implementation MPDraggingInfo

- (void)enumerateDraggingItemsWithOptions:(NSDraggingItemEnumerationOptions)o
                                  forView:(NSView *)view
                                  classes:(NSArray *)classes
                            searchOptions:(NSDictionary *)options
                               usingBlock:(id)block
{
}

@end


@interface MPEditingTests : MPDocumentTestCase
@end


@implementation MPEditingTests

- (void)setUp
{
    [super setUp];
    [self setPreference:@YES forKey:@"editorCompleteMatchingCharacters"];
    [self setPreference:@NO forKey:@"editorConvertTabs"];
}

/** Open text with the selection marked by "|", one for a caret. */
- (void)openMarked:(NSString *)marked
{
    NSArray *parts = [marked componentsSeparatedByString:@"|"];
    [self open:[parts componentsJoinedByString:@""]];
    self.editor.selectedRange = NSMakeRange(
        [parts[0] length], parts.count > 2 ? [parts[1] length] : 0);
}

- (NSString *)marked
{
    NSRange range = self.editor.selectedRange;
    NSMutableString *string = [self.editor.string mutableCopy];
    if (range.length)
        [string insertString:@"|" atIndex:NSMaxRange(range)];
    [string insertString:@"|" atIndex:range.location];
    return string;
}

- (void)perform:(SEL)action
{
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
    [self.document performSelector:action withObject:nil];
#pragma clang diagnostic pop
}

- (void)check:(SEL)action from:(NSString *)before to:(NSString *)after
{
    [self openMarked:before];
    [self perform:action];
    XCTAssertEqualObjects(self.marked, after, @"from %@", before);
}


#pragma mark - Unindent

- (void)testUnindentKeepsSelection
{
    SEL unindent = @selector(unindent:);
    [self check:unindent from:@"|    foo" to:@"|foo"];
    [self check:unindent from:@"a\n |   foo\nb" to:@"a\n|foo\nb"];
    [self check:unindent from:@"a\n    f|oo\nb" to:@"a\nf|oo\nb"];
    [self check:unindent from:@"a\n\tf|oo" to:@"a\nf|oo"];
    [self check:unindent from:@"  |    foo|" to:@"|  foo|"];
    [self check:unindent from:@"a\n|    b\n  c|\nd" to:@"a\n|b\nc|\nd"];
    [self check:unindent from:@"a\n    b|b\n  | c\nd" to:@"a\nb|b\n|c\nd"];
}

- (void)testUnindentBlankLine
{
    [self check:@selector(unindent:) from:@"|    \n    foo|" to:@"|\nfoo|"];
}


#pragma mark - Block toggles

- (void)testOrderedListKeepsText
{
    SEL toggle = @selector(toggleOrderedList:);
    [self check:toggle from:@"|5 apples\n7 pears|"
             to:@"1. |5 apples\n1. 7 pears|"];
    [self check:toggle from:@"|10 Downing Street"
             to:@"1. |10 Downing Street"];
}

- (void)testOrderedListTogglesOff
{
    SEL toggle = @selector(toggleOrderedList:);
    [self check:toggle from:@"|1. one\n2. two|" to:@"|one\ntwo|"];
    [self check:toggle from:@"9. a|b\n10. c|d" to:@"a|b\nc|d"];
    [self check:toggle from:@"|1. one\n\n1. two|" to:@"|one\n\ntwo|"];
    [self check:toggle from:@"x\n1|. one" to:@"x\n|one"];
}

- (void)testBlockTogglesRoundTrip
{
    for (NSString *name in @[@"toggleOrderedList:", @"toggleUnorderedList:",
                             @"toggleBlockquote:"])
    {
        for (NSString *text in @[@"x\n|one\n\ntwo|\ny", @"o|ne", @"a\n|"])
        {
            SEL action = NSSelectorFromString(name);
            [self openMarked:text];
            [self perform:action];
            XCTAssertNotEqualObjects(self.marked, text);
            [self perform:action];
            XCTAssertEqualObjects(self.marked, text, @"%@", name);
        }
    }
}


- (void)testLineCommandsDoNotWrapSingleCharacter
{
    [self check:@selector(unindent:) from:@"    *|" to:@"*|"];
    [self check:@selector(unindent:) from:@"\t\"|" to:@"\"|"];
    [self check:@selector(toggleBlockquote:) from:@"> *|" to:@"*|"];
    [self check:@selector(toggleUnorderedList:) from:@"* (|" to:@"(|"];
    [self check:@selector(toggleOrderedList:) from:@"|1. (|" to:@"|(|"];
}

- (void)testReturnKeepsLineEndings
{
    NSDictionary *cases = @{
        @"- a|\r\n- b\r\n": @"- a\r\n- |\r\n- b\r\n",
        @"> a|\r\nb": @"> a\r\n> |\r\nb",
        @"  a|\r\nb": @"  a\r\n  |\r\nb",
        @"a\r\nb|": @"a\r\nb\r\n|",
        @"1. a\r\n2. |": @"1. a\r\n\r\n|",
        @"- a|\n- b\n": @"- a\n- |\n- b\n",
        @"ab|": @"ab\n|",
    };
    [cases enumerateKeysAndObjectsUsingBlock:
        ^(NSString *before, NSString *after, BOOL *stop) {
            [self openMarked:before];
            [self.editor doCommandBySelector:@selector(insertNewline:)];
            XCTAssertEqualObjects(self.marked, after);
        }];
    [self check:@selector(insertNewParagraph:) from:@"a|\r\nb"
             to:@"a\r\n\r\n|\r\nb"];
}

- (void)testReturnEndsList
{
    for (NSString *marker in @[@"- ", @"2. "])
    {
        NSString *text = [NSString stringWithFormat:@"a\n\n%@|", marker];
        [self openMarked:text];
        [self.editor doCommandBySelector:@selector(insertNewline:)];
        XCTAssertEqualObjects(self.marked, @"a\n\n\n|", @"%@", marker);
    }
}


- (void)testReturnInCodeKeepsOnlyIndentation
{
    [self setPreference:@YES forKey:@"extensionFencedCode"];
    [self setPreference:@YES forKey:@"htmlDetectFrontMatter"];
    NSDictionary *cases = @{
        // In code
        @"```\n- a|\n```": @"```\n- a\n|\n```",
        @"```c\n  1. a|\n```": @"```c\n  1. a\n  |\n```",
        @"text\n~~~~\n~~~\n> a|": @"text\n~~~~\n~~~\n> a\n|",
        @"- x\n  ```\n  * a|\n  ```": @"- x\n  ```\n  * a\n  |\n  ```",
        @"---\ntags:\n- a|\n---\n": @"---\ntags:\n- a\n|\n---\n",
        @"> ```\n> - a|\n> ```": @"> ```\n> - a\n|\n> ```",
        // Not in code
        @"1. ```sh\n   npm i\n   ```\n2. b|":
            @"1. ```sh\n   npm i\n   ```\n2. b\n3. |",
        @"- ```\n  x\n  ```\n\ntext\n\n- a|":
            @"- ```\n  x\n  ```\n\ntext\n\n- a\n- |",
        @"---\n**Status:** draft\n\n* a|\n\n---\n":
            @"---\n**Status:** draft\n\n* a\n* |\n\n---\n",
        @"- a|": @"- a\n- |",
        @"```\nx\n```\n- a|": @"```\nx\n```\n- a\n- |",
        @"```x``` y\n- a|": @"```x``` y\n- a\n- |",
        @"---\na: b\n---\n- a|": @"---\na: b\n---\n- a\n- |",
        @"---\n\n- a|": @"---\n\n- a\n- |",
        @"a\n\n---\n- a|\n---\n": @"a\n\n---\n- a\n- |\n---\n",
    };
    [cases enumerateKeysAndObjectsUsingBlock:
        ^(NSString *before, NSString *after, BOOL *stop) {
            [self openMarked:before];
            [self.editor doCommandBySelector:@selector(insertNewline:)];
            XCTAssertEqualObjects(self.marked, after);
        }];

    [self setPreference:@NO forKey:@"extensionFencedCode"];
    [self openMarked:@"```\n- a|"];
    [self.editor doCommandBySelector:@selector(insertNewline:)];
    XCTAssertEqualObjects(self.marked, @"```\n- a\n- |");
}


#pragma mark - Matching characters

- (void)testBackspaceDeletesSelection
{
    [self openMarked:@"(|)abc|"];
    [self.editor doCommandBySelector:@selector(deleteBackward:)];
    XCTAssertEqualObjects(self.marked, @"(|");
}

- (void)testBackspaceDeletesPairAndUpdatesPreview
{
    [self openMarked:@"a (|) b"];
    [self.editor doCommandBySelector:@selector(deleteBackward:)];
    XCTAssertEqualObjects(self.marked, @"a | b");
    XCTAssertTrue([self waitForPreview:@"a b"]);
}

- (void)testSoftTabBackspaceUpdatesPreview
{
    [self setPreference:@YES forKey:@"editorConvertTabs"];
    [self openMarked:@"    |x"];
    [self.editor doCommandBySelector:@selector(deleteBackward:)];
    XCTAssertEqualObjects(self.marked, @"|x");
    XCTAssertTrue([self waitFor:^BOOL{
        return [[self evaluate:@"document.querySelectorAll('pre').length"]
            isEqualToString:@"0"];
    } timeout:5.0]);
}

- (NSString *)evaluate:(NSString *)script
{
    return [self.document.preview
        stringByEvaluatingJavaScriptFromString:script];
}

- (BOOL)waitForPreview:(NSString *)text
{
    return [self waitFor:^BOOL{
        return [[self evaluate:@"document.body.innerText.trim()"]
            isEqualToString:text];
    } timeout:5.0];
}

- (void)testUndoDoesNotCompleteMatchingCharacters
{
    for (NSString *text in @[@"a |(| b", @"a |\"| b"])
    {
        [self openMarked:text];
        [self.editor doCommandBySelector:@selector(deleteBackward:)];
        XCTAssertEqualObjects(self.editor.string, @"a  b");
        [self wait:0.1];
        [self.editor.undoManager undo];
        XCTAssertEqualObjects(self.marked, text);
        [self.editor.undoManager redo];
        XCTAssertEqualObjects(self.editor.string, @"a  b");
    }
}

- (void)testTypingStillCompletesMatchingCharacters
{
    [self openMarked:@"a | b"];
    [self.editor insertText:@"(" replacementRange:self.editor.selectedRange];
    XCTAssertEqualObjects(self.marked, @"a (|) b");
}


#pragma mark - Dragged text

- (void)testDraggedTextIsInserted
{
    [self openMarked:@"ab|"];
    MPDraggingInfo *info = [[MPDraggingInfo alloc] init];
    info.draggingPasteboard = [NSPasteboard pasteboardWithUniqueName];
    info.draggingSourceOperationMask = NSDragOperationCopy;
    info.draggingLocation = [self.editor convertPoint:
        NSMakePoint(NSMaxX(self.editor.bounds) - 1, 40) toView:nil];
    [info.draggingPasteboard clearContents];
    [info.draggingPasteboard writeObjects:@[@"new text"]];

    XCTAssertNotEqual([self.editor draggingEntered:(id)info],
                      NSDragOperationNone);
    XCTAssertNotEqual([self.editor draggingUpdated:(id)info],
                      NSDragOperationNone);
    XCTAssertTrue([self.editor prepareForDragOperation:(id)info]);
    XCTAssertTrue([self.editor performDragOperation:(id)info]);
    [self.editor concludeDragOperation:(id)info];
    XCTAssertTrue([self.editor.string containsString:@"new text"],
                  @"%@", self.editor.string);
}

- (void)testDraggedImageFilesAreEmbedded
{
    NSDictionary *types = @{
        @"a.jpg": @"image/jpeg", @"b.png": @"image/png", @"c.gif": @"image/gif",
    };
    for (NSString *name in types)
    {
        [self openMarked:@"ab|"];
        MPDraggingInfo *info = [[MPDraggingInfo alloc] init];
        info.draggingPasteboard = [NSPasteboard pasteboardWithUniqueName];
        info.draggingSourceOperationMask = NSDragOperationCopy;
        [info.draggingPasteboard clearContents];
        [info.draggingPasteboard writeObjects:@[[self write:@"x" to:name]]];
        XCTAssertEqual([self.editor draggingEntered:(id)info],
                       NSDragOperationCopy);
        XCTAssertEqual([self.editor draggingUpdated:(id)info],
                       NSDragOperationCopy);
        XCTAssertTrue([self.editor performDragOperation:(id)info]);
        NSString *text = [NSString stringWithFormat:
            @"ab![](data:%@;base64,eA==)", types[name]];
        XCTAssertEqualObjects(self.editor.string, text);
    }
}

- (void)testOtherDraggedFilesAreRefused
{
    [self openMarked:@"ab|"];
    for (NSString *name in @[@"a.pdf", @"b.md"])
    {
        MPDraggingInfo *info = [[MPDraggingInfo alloc] init];
        info.draggingPasteboard = [NSPasteboard pasteboardWithUniqueName];
        info.draggingSourceOperationMask = NSDragOperationCopy;
        [info.draggingPasteboard clearContents];
        [info.draggingPasteboard writeObjects:@[[self write:@"x" to:name]]];
        XCTAssertEqual([self.editor draggingEntered:(id)info],
                       NSDragOperationNone);
        XCTAssertEqual([self.editor draggingUpdated:(id)info],
                       NSDragOperationNone);
    }
}


#pragma mark - Dropped images

/** The app does this after every event, but a test is a single event. */
- (void)endUndoGroup
{
    while (self.editor.undoManager.groupingLevel)
        [self.editor.undoManager endUndoGrouping];
}

- (void)testUndoDroppedImage
{
    [self openMarked:@"|"];
    [self.editor insertText:@"hello world" replacementRange:NSMakeRange(0, 0)];
    [self endUndoGroup];
    [self.editor.undoManager beginUndoGrouping];
    self.editor.selectedRange = NSMakeRange(5, 0);

    NSString *path = [self.directory stringByAppendingPathComponent:@"a.jpg"];
    [[NSData dataWithBytes:"\xff\xd8\xff\xe0" length:4]
        writeToFile:path atomically:YES];
    MPDraggingInfo *info = [[MPDraggingInfo alloc] init];
    info.draggingPasteboard = [NSPasteboard pasteboardWithUniqueName];
    info.draggingSourceOperationMask = NSDragOperationCopy;
    [info.draggingPasteboard declareTypes:@[NSFilenamesPboardType] owner:nil];
    [info.draggingPasteboard setPropertyList:@[path]
                                     forType:NSFilenamesPboardType];

    XCTAssertTrue([self.editor performDragOperation:(id)info]);
    XCTAssertEqualObjects(
        self.editor.string,
        @"hello![](data:image/jpeg;base64,/9j/4A==) world");
    [self endUndoGroup];
    [self.editor.undoManager undo];
    XCTAssertEqualObjects(self.editor.string, @"hello world");
    [self.editor.undoManager undo];
    XCTAssertEqualObjects(self.editor.string, @"");
}

@end
