//
//  MPFileWatcher.m
//  MacDown
//

#import "MPFileWatcher.h"
#import <fcntl.h>

static NSTimeInterval const kMPFileWatcherDelay = 0.2;
static NSUInteger const kMPFileWatcherRetries = 25;


@interface MPFileWatcher ()
@property (copy) NSString *path;
@property (copy) void (^handler)(void);
@property (strong) dispatch_source_t source;
@property (assign) NSUInteger retries;
@property (assign) BOOL scheduled;
@end


@implementation MPFileWatcher

- (instancetype)initWithURL:(NSURL *)url handler:(void (^)(void))handler
{
    self = [super init];
    if (!self)
        return nil;
    self.path = url.path;
    self.handler = handler;
    [self start];
    return self;
}

- (void)dealloc
{
    [self stop];
}

- (void)stop
{
    self.handler = nil;
    [self cancelSource];
}

- (void)cancelSource
{
    if (self.source)
        dispatch_source_cancel(self.source);
    self.source = nil;
}

- (BOOL)start
{
    int file = open(self.path.fileSystemRepresentation, O_EVTONLY | O_CLOEXEC);
    if (file < 0)
        return NO;

    dispatch_source_t source = dispatch_source_create(
        DISPATCH_SOURCE_TYPE_VNODE, file,
        DISPATCH_VNODE_WRITE | DISPATCH_VNODE_EXTEND | DISPATCH_VNODE_DELETE
            | DISPATCH_VNODE_RENAME | DISPATCH_VNODE_REVOKE,
        dispatch_get_main_queue());
    __weak MPFileWatcher *weakSelf = self;
    dispatch_source_set_event_handler(source, ^{
        unsigned long replaced = dispatch_source_get_data(source)
            & (DISPATCH_VNODE_DELETE | DISPATCH_VNODE_RENAME
               | DISPATCH_VNODE_REVOKE);
        if (replaced)
            [weakSelf cancelSource];
        weakSelf.retries = 0;
        [weakSelf schedule];
    });
    dispatch_source_set_cancel_handler(source, ^{
        close(file);
    });
    self.source = source;
    dispatch_resume(source);
    return YES;
}

/** Wait a moment, because one save can cause several events. */
- (void)schedule
{
    if (self.scheduled)
        return;
    self.scheduled = YES;
    __weak MPFileWatcher *weakSelf = self;
    dispatch_after(
        dispatch_time(DISPATCH_TIME_NOW, kMPFileWatcherDelay * NSEC_PER_SEC),
        dispatch_get_main_queue(), ^{
            [weakSelf fire];
        });
}

- (void)fire
{
    self.scheduled = NO;
    if (!self.handler)
        return;

    // A program can delete the file before it writes the new one.
    if (!self.source && ![self start])
    {
        if (self.retries++ < kMPFileWatcherRetries)
            [self schedule];
        return;
    }
    self.handler();
}

@end
