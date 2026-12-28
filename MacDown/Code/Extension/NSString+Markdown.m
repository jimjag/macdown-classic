//
//  NSString+Markdown.m
//  MacDown
//

#import "NSString+Markdown.h"
#import "NSString+Lookup.h"

typedef NS_ENUM(NSUInteger, MPBlockType)
{
    MPBlockNone,
    MPBlockParagraph,
    MPBlockQuote,
    MPBlockList,
    MPBlockTable,
};

NS_INLINE NSTextCheckingResult *MPMatch(NSString *pattern, NSString *line)
{
    static NSCache *cache = nil;
    static dispatch_once_t token;
    dispatch_once(&token, ^{
        cache = [[NSCache alloc] init];
    });
    NSRegularExpression *regex = [cache objectForKey:pattern];
    if (!regex)
    {
        regex = [NSRegularExpression regularExpressionWithPattern:pattern
                                                          options:0
                                                            error:NULL];
        [cache setObject:regex forKey:pattern];
    }
    return [regex firstMatchInString:line options:0
                               range:NSMakeRange(0, line.length)];
}

static NSString * const kMPBlankPattern = @"^\\s*$";
static NSString * const kMPFencePattern =
    @"^(\\s*)(`{3,}|~{3,})(?!.*(?:```|~~~)).*$";
// The same, but also after the markers of a quote or a list item.
static NSString * const kMPNestedFencePattern =
    @"^(?:\\s|>|[*+-]\\s|[0-9]+\\.\\s)*+(`{3,}|~{3,})(?!.*(?:```|~~~)).*$";
static NSString * const kMPRulePattern =
    @"^ {0,3}(?:(?:\\* *){3,}|(?:- *){3,}|(?:_ *){3,})$";
static NSString * const kMPUnderlinePattern = @"^(?:=+|-+) *$";
static NSString * const kMPItemPattern = @"^ *(?:[*+-]|[0-9]+\\.) ";
static NSString * const kMPQuotePattern = @"^ {0,3}>";
static NSString * const kMPFootnotePattern = @"^ {0,3}\\[\\^[^\\]]*\\]:";
// The %@ is the name. The address and the title can be on lines of their own.
static NSString * const kMPDefinitionFormat =
    @"(?m)^ {0,3}\\[%@\\]: *+[\\r\\n]?+ *+<?+[^ \\r\\n]++ *+"
    @"(?:$(?:[\\r\\n] *[\"'(][^\\r\\n]+[\"')] *$)?|[\"'(][^\\r\\n]+[\"')] *$)";
static NSString * const kMPTableRulePattern = @"^(?=.*\\|)(?=.*-)[ |:-]+$";
static NSString * const kMPImagePattern =
    @"^ {0,3}(?:!\\[[^\\]]*\\](?:\\([^()]*+(?:\\([^()]*\\)[^()]*+)*\\)"
    @"|\\[[^\\]]*\\])|<img [^>]*>) *$";
static NSString * const kMPReferencePattern = @"^ *!\\[([^\\]]*)\\]\\[([^\\]]*)\\]";
static NSString * const kMPTagPattern =
    @"^<(blockquote|del|div|dl|fieldset|figure|form|h[1-6]|iframe|ins|math"
    @"|noscript|ol|p|pre|script|style|table|ul)[ >]";


@implementation NSString (Markdown)

/** Call the block with every line, and move to the location that it returns. */
- (void)scanLinesFrom:(NSUInteger)location
           usingBlock:(NSUInteger (^)(NSString *line, NSRange range,
                                      NSUInteger next))block
{
    while (location < self.length)
    {
        NSUInteger end = 0;
        NSUInteger next = 0;
        [self getLineStart:NULL end:&next contentsEnd:&end
                  forRange:NSMakeRange(location, 0)];
        NSRange range = NSMakeRange(location, end - location);
        location = block([self substringWithRange:range], range, next);
    }
}

- (BOOL)isCodeAtLocation:(NSUInteger)location
         withFencedCode:(BOOL)fencedCode frontMatter:(BOOL)frontMatter
{
    NSUInteger start = 0;
    if (frontMatter)
        [self frontMatter:&start];
    if (location < start)
        return YES;

    __block NSString *closing = nil;
    __block BOOL result = NO;
    [self scanLinesFrom:start usingBlock:
        ^(NSString *line, NSRange range, NSUInteger next) {
            BOOL last = location <= NSMaxRange(range);
            if (closing)
            {
                result = YES;
                if (MPMatch(closing, line))
                {
                    result = NO;
                    closing = nil;
                }
            }
            else if (last)
            {
                // The opening line itself is not code.
            }
            else if (fencedCode)
            {
                NSTextCheckingResult *fence =
                    MPMatch(kMPNestedFencePattern, line);
                if (fence)
                {
                    NSRange marks = [fence rangeAtIndex:1];
                    closing = [NSString stringWithFormat:
                        @"^[\\s>]*%C{%lu,}\\s*$",
                        [line characterAtIndex:marks.location], marks.length];
                }
            }
            return last ? self.length : next;
        }];
    return result;
}

- (NSArray<NSValue *> *)scrollAnchorsFrom:(NSUInteger)start
                          withFencedCode:(BOOL)fencedCode
{
    NSMutableArray *anchors = [NSMutableArray array];
    __block MPBlockType block = MPBlockNone;
    __block BOOL afterBlank = NO;
    __block NSString *closing = nil;
    NSMutableSet *unclosedTags = [NSMutableSet set];
    [self scanLinesFrom:start usingBlock:
        ^NSUInteger(NSString *line, NSRange range, NSUInteger next) {
            NSUInteger definitionEnd = [self endOfDefinitionAt:range.location];
            if (definitionEnd != NSNotFound)
            {
                // Hoedown replaces these with a blank line before it parses.
                line = @"";
                next = definitionEnd;
            }
            if ([line rangeOfString:@"\t"].length)
                line = [line stringByReplacingOccurrencesOfString:@"\t"
                                                       withString:@"    "];
            if (closing)
            {
                if (MPMatch(closing, line))
                    closing = nil;
                return next;
            }
            if (!line.length || MPMatch(kMPBlankPattern, line))
            {
                if (block == MPBlockParagraph)
                    block = MPBlockNone;
                afterBlank = YES;
                return next;
            }

            BOOL wasBlank = afterBlank;
            afterBlank = NO;

            // Most lines are plain text, which needs none of the checks below.
            if ((block == MPBlockNone || block == MPBlockParagraph)
                && isalpha([line characterAtIndex:0])
                && [line rangeOfString:@"|"].location == NSNotFound)
            {
                block = MPBlockParagraph;
                return next;
            }

            BOOL isRule = MPMatch(kMPRulePattern, line) != nil;
            if (block == MPBlockList)
            {
                // An underlined item is a heading, and ends the list.
                BOOL isItem = !isRule && MPMatch(kMPItemPattern, line);
                BOOL isHeading = isItem && MPMatch(
                    kMPUnderlinePattern, [self lineAtLocation:next]);
                if (!isHeading
                    && (!wasBlank || [line hasPrefix:@" "] || isItem))
                    return next;
                block = MPBlockNone;
            }
            else if (block == MPBlockQuote)
            {
                if (!wasBlank || MPMatch(kMPQuotePattern, line))
                    return next;
                block = MPBlockNone;
            }
            else if (block == MPBlockTable)
            {
                if (!wasBlank && [line rangeOfString:@"|"].length)
                    return next;
                block = MPBlockNone;
            }

            if ([line hasPrefix:@"#"])
            {
                if (MPMatch(@"^#.*[^# ]", line))
                    [anchors addObject:[NSValue valueWithRange:range]];
                block = MPBlockNone;
                return next;
            }
            if (MPMatch(kMPUnderlinePattern, line)
                && (block == MPBlockParagraph || !isRule))
            {
                if (block == MPBlockParagraph)
                    range = [self rangeOfLineBefore:range.location];
                [anchors addObject:[NSValue valueWithRange:range]];
                block = MPBlockNone;
                return next;
            }
            if (isRule)
            {
                block = MPBlockNone;
                return next;
            }
            if (MPMatch(kMPQuotePattern, line))
            {
                block = MPBlockQuote;
                return next;
            }
            if (block == MPBlockParagraph)
                return next;

            // Hoedown only starts these blocks outside of a paragraph.
            if ([line hasPrefix:@"<"])
            {
                NSUInteger end = [self endOfHTMLBlockAt:range withLine:line
                                               unclosed:unclosedTags];
                if (end != NSNotFound)
                    return end;
            }
            NSTextCheckingResult *fence =
                fencedCode ? MPMatch(kMPFencePattern, line) : nil;
            if (fence && [fence rangeAtIndex:1].length < 4)
            {
                closing = [NSString stringWithFormat:@"^%@ *$",
                    [line substringToIndex:NSMaxRange([fence rangeAtIndex:2])]];
                return next;
            }
            if ([line hasPrefix:@"    "])
                return next;

            if (MPMatch(kMPFootnotePattern, line))
                return next;

            NSString *following = [self lineAtLocation:next];
            BOOL underlined = MPMatch(kMPUnderlinePattern, following) != nil;
            if ([line rangeOfString:@"|"].length
                && MPMatch(kMPTableRulePattern, following))
            {
                block = MPBlockTable;
                return next;
            }
            if (MPMatch(kMPItemPattern, line) && !underlined)
            {
                block = MPBlockList;
                return next;
            }
            BOOL ends = !underlined
                && (MPMatch(kMPBlankPattern, following)
                    || MPMatch(kMPRulePattern, following)
                    || MPMatch(kMPQuotePattern, following)
                    || [following hasPrefix:@"#"]
                    || [self isUnderlinedLineAtLocation:next]);
            if (MPMatch(kMPImagePattern, line) && ends
                && [self isReferenceDefinedInLine:line])
                [anchors addObject:[NSValue valueWithRange:range]];
            block = MPBlockParagraph;
            return next;
        }];
    return anchors;
}

/** The line at a location, or an empty one if it starts a link definition. */
- (NSString *)lineAtLocation:(NSUInteger)location
{
    if ([self endOfDefinitionAt:location] != NSNotFound)
        return @"";
    __block NSString *result = @"";
    [self scanLinesFrom:location usingBlock:
        ^(NSString *line, NSRange range, NSUInteger next) {
            result = line;
            return self.length;
        }];
    return result;
}

- (NSRange)rangeOfLineBefore:(NSUInteger)location
{
    NSUInteger start = 0;
    NSUInteger end = 0;
    [self getLineStart:&start end:NULL contentsEnd:&end
              forRange:NSMakeRange(location - 1, 0)];
    return NSMakeRange(start, end - start);
}

/** Find the start of the line after a link definition. */
- (NSUInteger)endOfDefinitionAt:(NSUInteger)location
{
    if (location >= self.length)
        return NSNotFound;
    unichar first = [self characterAtIndex:location];
    if (first != '[' && first != ' ')
        return NSNotFound;

    static NSRegularExpression *regex = nil;
    static dispatch_once_t token;
    dispatch_once(&token, ^{
        NSString *pattern = [NSString stringWithFormat:kMPDefinitionFormat,
                             @"(?!\\^)[^\\]\\r\\n]*"];
        regex = [NSRegularExpression regularExpressionWithPattern:pattern
                                                          options:0
                                                            error:NULL];
    });
    NSRange found = [regex
        rangeOfFirstMatchInString:self options:NSMatchingAnchored
                            range:NSMakeRange(location,
                                              self.length - location)];
    if (found.location == NSNotFound)
        return NSNotFound;
    return NSMaxRange([self lineRangeForRange:found]);
}

/** Whether the image in a line has a source, which can be elsewhere. */
- (BOOL)isReferenceDefinedInLine:(NSString *)line
{
    NSTextCheckingResult *reference = MPMatch(kMPReferencePattern, line);
    if (!reference)
        return YES;
    NSRange name = [reference rangeAtIndex:2];
    if (!name.length)
        name = [reference rangeAtIndex:1];
    NSString *pattern = [NSString stringWithFormat:
        kMPDefinitionFormat, [NSRegularExpression
            escapedPatternForString:[line substringWithRange:name]]];
    return [self rangeOfString:pattern options:NSRegularExpressionSearch
            | NSCaseInsensitiveSearch].location != NSNotFound;
}

- (BOOL)isUnderlinedLineAtLocation:(NSUInteger)location
{
    NSUInteger next = NSMaxRange(
        [self lineRangeForRange:NSMakeRange(location, 0)]);
    return next < self.length
        && MPMatch(kMPUnderlinePattern, [self lineAtLocation:next]);
}

/** Find the end of a comment, or of an element with a blank line after it. */
- (NSUInteger)endOfHTMLBlockAt:(NSRange)range withLine:(NSString *)line
                      unclosed:(NSMutableSet *)unclosedTags
{
    NSString *pattern = nil;
    NSTextCheckingResult *tag = MPMatch(kMPTagPattern, line);
    if (tag)
        pattern = [NSString stringWithFormat:
            @"</%@>[ \\t]*(?:$|\\R[ \\t]*(?:$|\\R))",
            [line substringWithRange:[tag rangeAtIndex:1]]];
    else if ([line hasPrefix:@"<!--"])
        pattern = @"-->[ \\t]*(?:$|\\R)";
    if (!pattern || [unclosedTags containsObject:pattern])
        return NSNotFound;

    NSRange found = [self
        rangeOfString:pattern options:NSRegularExpressionSearch
                range:NSMakeRange(range.location,
                                  self.length - range.location)];
    if (found.location == NSNotFound)
    {
        // Do not search the rest of the text again for the next such tag.
        [unclosedTags addObject:pattern];
        return NSNotFound;
    }
    return NSMaxRange(found);
}

@end
