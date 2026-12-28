//
//  MPDocumentTestCase.h
//  MacDown
//

#import <WebKit/WebKit.h>
#import <XCTest/XCTest.h>
#import "MPDocument.h"
#import "MPPreferences.h"
#import "MPRenderer.h"

@interface MPDocument (Testing)
@property (readonly) NSTextView *editor;
@property (readonly) WebView *preview;
@property (readonly) MPRenderer *renderer;
@property (readonly) NSString *loadedString;
@property (readonly) BOOL alreadyRenderingInWeb;
- (void)unindent:(id)sender;
- (void)toggleOrderedList:(id)sender;
- (void)toggleUnorderedList:(id)sender;
- (void)toggleBlockquote:(id)sender;
- (void)openOrCreateFileForUrl:(NSURL *)url;
@end


/** Opens real documents from a temporary directory. */
@interface MPDocumentTestCase : XCTestCase

@property (copy) NSString *directory;
@property (strong) MPDocument *document;
@property (readonly) NSTextView *editor;
@property (readonly) MPPreferences *preferences;

- (void)setPreference:(id)value forKey:(NSString *)key;
- (NSURL *)write:(NSString *)content to:(NSString *)name;
- (void)open:(NSString *)content;
- (void)wait:(NSTimeInterval)interval;
- (BOOL)waitFor:(BOOL (^)(void))condition timeout:(NSTimeInterval)timeout;

@end
