//
//  MPTextFormat.h
//  MacDown
//

#import <Foundation/Foundation.h>

/** The text encoding and byte order mark of a file. */
@interface MPTextFormat : NSObject

/** UTF-8 without a byte order mark. */
+ (instancetype)defaultFormat;

/** Decode a text file.
 *
 * @param format On return, the format that turns the string back into the data.
 * @return The text, or nil if the data does not look like text.
 */
+ (NSString *)stringWithData:(NSData *)data format:(MPTextFormat **)format;

/** Encode text, or return nil if the encoding cannot represent it. */
- (NSData *)dataWithString:(NSString *)string;

@end
