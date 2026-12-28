//
//  MPTextFormat.m
//  MacDown
//

#import "MPTextFormat.h"

/** Whether most of the characters outside ASCII are valid UTF-8.
 *
 * Text in other encodings has few such characters. To read damaged UTF-8 as
 * one of them would garble every character that is still intact.
 */
static BOOL MPIsDamagedUTF8(NSData *data)
{
    const unsigned char *bytes = data.bytes;
    NSUInteger length = data.length;
    NSUInteger valid = 0;
    NSUInteger invalid = 0;
    for (NSUInteger i = 0; i < length; i++)
    {
        unsigned char c = bytes[i];
        if (c < 0x80)
            continue;
        NSUInteger extra = 0;
        if (c >= 0xc2 && c <= 0xdf)
            extra = 1;
        else if (c >= 0xe0 && c <= 0xef)
            extra = 2;
        else if (c >= 0xf0 && c <= 0xf4)
            extra = 3;
        NSUInteger found = 0;
        while (found < extra && i + found + 1 < length
               && (bytes[i + found + 1] & 0xc0) == 0x80)
            found++;
        if (extra && found == extra)
        {
            valid++;
            i += extra;
        }
        else
        {
            invalid++;
        }
    }
    return valid > invalid;
}


@interface MPTextFormat ()
@property (assign) NSStringEncoding encoding;
@property (copy) NSData *mark;
@end


@implementation MPTextFormat

+ (instancetype)formatWithEncoding:(NSStringEncoding)encoding mark:(NSData *)mark
{
    MPTextFormat *format = [[self alloc] init];
    format.encoding = encoding;
    format.mark = mark;
    return format;
}

+ (instancetype)defaultFormat
{
    return [self formatWithEncoding:NSUTF8StringEncoding mark:[NSData data]];
}

/** Read the byte order mark, if there is one. */
+ (instancetype)markedFormatOfData:(NSData *)data
{
    // UTF-32 must come before UTF-16, which starts with the same bytes.
    static const struct {
        const char *bytes;
        NSUInteger length;
        NSStringEncoding encoding;
    } marks[] = {
        {"\xef\xbb\xbf", 3, NSUTF8StringEncoding},
        {"\xff\xfe\0\0", 4, NSUTF32LittleEndianStringEncoding},
        {"\0\0\xfe\xff", 4, NSUTF32BigEndianStringEncoding},
        {"\xff\xfe", 2, NSUTF16LittleEndianStringEncoding},
        {"\xfe\xff", 2, NSUTF16BigEndianStringEncoding},
    };
    for (size_t i = 0; i < sizeof(marks) / sizeof(marks[0]); i++)
    {
        // Some programs add a mark to a file that already has one.
        NSUInteger length = 0;
        while (data.length >= length + marks[i].length
               && !memcmp((const char *)data.bytes + length, marks[i].bytes,
                          marks[i].length))
            length += marks[i].length;
        if (length)
            return [self formatWithEncoding:marks[i].encoding mark:
                [data subdataWithRange:NSMakeRange(0, length)]];
    }
    return nil;
}

+ (NSStringEncoding)guessEncodingOfData:(NSData *)data
{
    NSDictionary *options = @{
        NSStringEncodingDetectionAllowLossyKey: @NO,
        NSStringEncodingDetectionLikelyLanguageKey:
            [NSLocale preferredLanguages].firstObject ?: @"en",
    };
    return [NSString stringEncodingForData:data encodingOptions:options
                           convertedString:NULL usedLossyConversion:NULL];
}

/** Formats for data that is not Unicode, most likely first. */
+ (NSArray<MPTextFormat *> *)legacyFormatsOfData:(NSData *)data
{
    // Text in the older encodings has no null bytes, but most other files do.
    if (memchr(data.bytes, 0, data.length) || MPIsDamagedUTF8(data))
        return @[];

    NSMutableArray *formats = [NSMutableArray array];
    for (NSNumber *encoding in @[@([self guessEncodingOfData:data]),
                                 @(NSWindowsCP1252StringEncoding),
                                 @(NSISOLatin1StringEncoding)])
    {
        if (encoding.unsignedIntegerValue)
            [formats addObject:[self
                formatWithEncoding:encoding.unsignedIntegerValue
                              mark:[NSData data]]];
    }
    return formats;
}

+ (NSString *)stringWithData:(NSData *)data format:(MPTextFormat **)format
{
    MPTextFormat *unicode = [self markedFormatOfData:data];
    if (!unicode)
        unicode = [self defaultFormat];
    NSString *string = [unicode stringWithData:data];
    if (string)
    {
        if (format)
            *format = unicode;
        return string;
    }
    for (MPTextFormat *candidate in [self legacyFormatsOfData:data])
    {
        string = [candidate stringWithData:data];
        if (string)
        {
            if (format)
                *format = candidate;
            return string;
        }
    }
    return nil;
}

- (NSString *)stringWithData:(NSData *)data
{
    NSUInteger start = self.mark.length;
    NSString *string = [self decode:
        [data subdataWithRange:NSMakeRange(start, data.length - start)]];
    // The text must turn back into the same bytes, or saving would change
    // parts of the file that nobody edited.
    if (![[self dataWithString:string] isEqualToData:data])
        return nil;
    return string;
}

- (NSString *)decode:(NSData *)text
{
    return [[NSString alloc] initWithData:text encoding:self.encoding];
}

- (NSData *)dataWithString:(NSString *)string
{
    NSData *text = [string dataUsingEncoding:self.encoding];
    // Some encodings replace a character with a similar one.
    if (!text || ![[self decode:text] isEqualToString:string])
        return nil;
    NSMutableData *data = [self.mark mutableCopy];
    [data appendData:text];
    return data;
}

@end
