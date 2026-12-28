//
//  MPFileWatcher.h
//  MacDown
//

#import <Foundation/Foundation.h>

/** Reports changes to a file, including its replacement by a new one. */
@interface MPFileWatcher : NSObject

/** The handler is called on the main queue. */
- (instancetype)initWithURL:(NSURL *)url handler:(void (^)(void))handler;
- (void)stop;

@end
