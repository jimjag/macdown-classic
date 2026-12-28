//
//  NSString+Markdown.h
//  MacDown
//

#import <Foundation/Foundation.h>

@interface NSString (Markdown)

/** Whether a location is in a fenced code block or in front matter. */
- (BOOL)isCodeAtLocation:(NSUInteger)location
         withFencedCode:(BOOL)fencedCode frontMatter:(BOOL)frontMatter;

/** The lines that become top-level headings, or paragraphs with only an image.
 *
 * This follows the block rules of Hoedown, so that the result matches the
 * elements of the preview one to one.
 *
 * @param start The end of the front matter.
 * @return The range of each line, without its line break.
 */
- (NSArray<NSValue *> *)scrollAnchorsFrom:(NSUInteger)start
                          withFencedCode:(BOOL)fencedCode;

@end
