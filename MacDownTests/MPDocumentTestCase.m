//
//  MPDocumentTestCase.m
//  MacDown
//

#import "MPDocumentTestCase.h"

@interface MPDocumentTestCase ()
@property (strong) NSMutableDictionary *savedPreferences;
@end


@implementation MPDocumentTestCase

- (NSTextView *)editor
{
    return self.document.editor;
}

- (MPPreferences *)preferences
{
    return [MPPreferences sharedInstance];
}

- (void)setUp
{
    [super setUp];
    self.savedPreferences = [NSMutableDictionary dictionary];
    self.directory = [NSTemporaryDirectory().stringByResolvingSymlinksInPath
        stringByAppendingPathComponent:[NSUUID UUID].UUIDString];
    [[NSFileManager defaultManager]
              createDirectoryAtPath:self.directory
        withIntermediateDirectories:YES attributes:nil error:NULL];
}

- (void)tearDown
{
    NSDocumentController *c = [NSDocumentController sharedDocumentController];
    for (NSDocument *document in [c.documents copy])
        [document close];
    self.document = nil;
    [self.savedPreferences enumerateKeysAndObjectsUsingBlock:
        ^(NSString *key, id value, BOOL *stop) {
            [self.preferences setValue:value forKey:key];
        }];
    [self wait:0.1];
    [[NSFileManager defaultManager] removeItemAtPath:self.directory error:NULL];
    [super tearDown];
}

- (void)setPreference:(id)value forKey:(NSString *)key
{
    if (!self.savedPreferences[key])
        self.savedPreferences[key] = [self.preferences valueForKey:key];
    [self.preferences setValue:value forKey:key];
}

- (NSURL *)write:(NSString *)content to:(NSString *)name
{
    NSURL *url = [NSURL fileURLWithPath:
        [self.directory stringByAppendingPathComponent:name]];
    XCTAssertTrue([content writeToURL:url atomically:YES
                             encoding:NSUTF8StringEncoding error:NULL]);
    return url;
}

- (void)open:(NSString *)content
{
    [self.document close];
    NSURL *url = [self write:content to:
        [[NSUUID UUID].UUIDString stringByAppendingPathExtension:@"md"]];
    [self show:[[MPDocument alloc]
        initWithContentsOfURL:url ofType:@"net.daringfireball.markdown"
                        error:NULL]];
    XCTAssertTrue([self waitFor:^BOOL{
        return !self.document.loadedString
            && [self.editor.string isEqualToString:content];
    } timeout:5.0]);
}

- (void)openUntitled:(NSString *)content
{
    [self.document close];
    [self show:[[MPDocument alloc]
        initWithType:@"net.daringfireball.markdown" error:NULL]];
    [self wait:0.2];
    self.editor.string = content;
}

- (void)show:(MPDocument *)document
{
    self.document = document;
    [[NSDocumentController sharedDocumentController] addDocument:document];
    [document makeWindowControllers];
    [document showWindows];
}

- (void)wait:(NSTimeInterval)interval
{
    [[NSRunLoop currentRunLoop]
        runUntilDate:[NSDate dateWithTimeIntervalSinceNow:interval]];
}

- (BOOL)waitFor:(BOOL (^)(void))condition timeout:(NSTimeInterval)timeout
{
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:timeout];
    while (!condition())
    {
        if (limit.timeIntervalSinceNow < 0)
            return NO;
        [self wait:0.05];
    }
    return YES;
}

@end
