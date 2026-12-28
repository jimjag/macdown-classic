//
//  MPEditorView.m
//  MacDown
//
//  Created by Tzu-ping Chung  on 30/8.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//

#import "MPEditorView.h"
#import "NSTextView+Autocomplete.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>


NS_INLINE BOOL MPAreRectsEqual(NSRect r1, NSRect r2)
{
    return (r1.origin.x == r2.origin.x && r1.origin.y == r2.origin.y
            && r1.size.width == r2.size.width
            && r1.size.height == r2.size.height);
}


@interface MPEditorView ()

@property NSRect contentRect;
@property CGFloat trailingHeight;

@end


@implementation MPEditorView

#pragma mark - Accessors

@synthesize contentRect = _contentRect;
@synthesize scrollsPastEnd = _scrollsPastEnd;

- (BOOL)scrollsPastEnd
{
    @synchronized(self) {
        return _scrollsPastEnd;
    }
}

- (NSArray<NSString *> *)acceptableDragTypes
{
    return [[super acceptableDragTypes]
        arrayByAddingObject:NSPasteboardTypeFileURL];
}

- (NSURL *)draggedImageFile:(id<NSDraggingInfo>)sender
{
    NSDictionary *options = @{
        NSPasteboardURLReadingFileURLsOnlyKey: @YES,
        NSPasteboardURLReadingContentsConformToTypesKey:
            @[UTTypeImage.identifier],
    };
    return [sender.draggingPasteboard readObjectsForClasses:@[[NSURL class]]
                                                    options:options].firstObject;
}

/** How to handle a dragged file, or nil if this is not a file. */
- (NSNumber *)operationForDraggedFile:(id<NSDraggingInfo>)sender
{
    if ([self draggedImageFile:sender])
    {
        NSDragOperation mask = sender.draggingSourceOperationMask;
        if (mask & NSDragOperationCopy)
            return @(NSDragOperationCopy);
        return @(mask & NSDragOperationLink);
    }
    NSArray *types = sender.draggingPasteboard.types;
    if ([types containsObject:NSFilenamesPboardType]
        || [types containsObject:NSPasteboardTypeFileURL])
        return @(NSDragOperationNone);
    return nil;
}

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender
{
    NSNumber *operation = [self operationForDraggedFile:sender];
    return operation ? operation.unsignedIntegerValue
        : [super draggingEntered:sender];
}

- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)sender
{
    NSNumber *operation = [self operationForDraggedFile:sender];
    return operation ? operation.unsignedIntegerValue
        : [super draggingUpdated:sender];
}

- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender
{
    if (![self operationForDraggedFile:sender])
        return [super performDragOperation:sender];

    NSURL *url = [self draggedImageFile:sender];
    NSData *data = url ? [NSData dataWithContentsOfURL:url] : nil;
    if (!data)
        return NO;
    UTType *type = nil;
    [url getResourceValue:&type forKey:NSURLContentTypeKey error:NULL];
    NSString *image = [NSString stringWithFormat:@"![](data:%@;base64,%@)",
                       type.preferredMIMEType ?: @"image/jpeg",
                       [data base64EncodedStringWithOptions:0]];
    [self breakUndoCoalescing];
    [self insertText:image
        replacementRange:NSMakeRange(self.selectedRange.location, 0)];
    [self breakUndoCoalescing];
    return YES;
}


- (void)setScrollsPastEnd:(BOOL)scrollsPastEnd
{
    @synchronized(self) {
        _scrollsPastEnd = scrollsPastEnd;
        if (scrollsPastEnd)
        {
            [[NSOperationQueue mainQueue] addOperationWithBlock:^{
                [self updateContentGeometry];
            }];
        }
        else
        {
            // Clears contentRect to fallback to self.frame.
            self.contentRect = NSZeroRect;
        }
    }
}

- (NSRect)contentRect
{
    @synchronized(self) {
        if (MPAreRectsEqual(_contentRect, NSZeroRect))
            return self.frame;
        return _contentRect;
    }
}

- (void)setContentRect:(NSRect)rect
{
    @synchronized(self) {
        _contentRect = rect;
    }
}

- (void)setFrameSize:(NSSize)newSize
{
    if (self.scrollsPastEnd)
    {
        CGFloat ch = self.contentRect.size.height;
        CGFloat eh = self.enclosingScrollView.contentSize.height;
        CGFloat offset = ch < eh ? ch : eh;
        offset -= self.trailingHeight + 2 * self.textContainerInset.height;
        if (offset > 0)
            newSize.height += offset;
    }
    [super setFrameSize:newSize];
}

/** Overriden to perform extra operation on initial text setup.
 *
 * When we first launch the editor, -didChangeText will *not* be called, so we
 * override this to perform required resizing. The -updateContentRect is wrapped
 * inside an NSOperation to be invoked later since the layout manager will not
 * be invoked when the text is first set.
 *
 * @see didChangeText
 * @see updateContentRect
 */
- (void)setString:(NSString *)string
{
    [super setString:string];
    if (self.scrollsPastEnd)
    {
        [[NSOperationQueue mainQueue] addOperationWithBlock:^{
            [self updateContentGeometry];
        }];
    }
}


#pragma mark - Overrides

- (void)insertNewline:(id)sender
{
    NSRange range = self.selectedRange;
    NSString *lineBreak = [self lineBreakAtLocation:range.location];
    if ([lineBreak isEqualToString:@"\n"])
        [super insertNewline:sender];
    else
        [self insertText:lineBreak replacementRange:range];
}

/** Overriden to perform extra operation on text change.
 *
 * Updates content height, and invoke the resizing method to apply it.
 *
 * @see updateContentRect
 */
- (void)didChangeText
{
    [super didChangeText];
    if (self.scrollsPastEnd)
        [self updateContentGeometry];
}


#pragma mark - Private

- (void)updateContentGeometry
{
    static NSCharacterSet *visibleCharacterSet = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSCharacterSet *ws = [NSCharacterSet whitespaceAndNewlineCharacterSet];
        visibleCharacterSet = ws.invertedSet;
    });

    NSString *content = self.string;
    NSLayoutManager *manager = self.layoutManager;
    NSTextContainer *container = self.textContainer;
    NSRect r = [manager usedRectForTextContainer:container];

    NSRange lastRange = [content rangeOfCharacterFromSet:visibleCharacterSet
                                                 options:NSBackwardsSearch];
    NSRect junkRect = r;
    if (lastRange.location != NSNotFound)
    {
        NSUInteger contentLength = content.length;
        NSUInteger firstJunkLocation = lastRange.location + lastRange.length;
        NSRange junkRange = NSMakeRange(firstJunkLocation,
                                        contentLength - firstJunkLocation);
        junkRect = [manager boundingRectForGlyphRange:junkRange
                                      inTextContainer:container];
    }
    self.trailingHeight = junkRect.size.height;

    NSSize inset = self.textContainerInset;
    r.size.width += 2 * inset.width;
    r.size.height += 2 * inset.height;
    self.contentRect = r;

    [self setFrameSize:self.frame.size];    // Force size update.
}

@end
