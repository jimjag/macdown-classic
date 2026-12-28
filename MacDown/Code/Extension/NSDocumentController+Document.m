//
//  NSDocumentController+Document.m
//  MacDown
//
//  Created by Tzu-ping Chung on 25/1.
//  Copyright (c) 2015 Tzu-ping Chung . All rights reserved.
//

#import "NSDocumentController+Document.h"

NSURL *MPURLByResolvingLinks(NSURL *url)
{
    url = [NSURL fileURLWithPath:url.path];
    NSURLBookmarkResolutionOptions options =
        NSURLBookmarkResolutionWithoutUI
        | NSURLBookmarkResolutionWithoutMounting;
    NSURL *target = [NSURL URLByResolvingAliasFileAtURL:url options:options
                                                  error:NULL];
    return (target ? target : url).URLByResolvingSymlinksInPath;
}


@implementation NSDocumentController (Document)

- (__kindof NSDocument *)createNewEmptyDocumentForURL:(NSURL *)url
        display:(BOOL)display error:(NSError * __autoreleasing *)error
{
    [[NSFileManager defaultManager] createFileAtPath:[url path]
                                            contents:[NSData data]
                                          attributes:nil];

    NSDocument *doc = [self openUntitledDocumentAndDisplay:display
                                                     error:error];
    if (!doc)
        return doc;

    doc.draft = YES;
    doc.fileURL = url;
    return doc;
}

- (void)openFileAtURL:(NSURL *)url
    completionHandler:(void (^)(NSDocument *document, BOOL wasOpen,
                                NSError *error))handler
{
    [self openDocumentWithContentsOfURL:MPURLByResolvingLinks(url) display:YES
                      completionHandler:handler];
}

@end
