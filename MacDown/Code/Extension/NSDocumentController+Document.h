//
//  NSDocumentController+Document.h
//  MacDown
//
//  Created by Tzu-ping Chung on 25/1.
//  Copyright (c) 2015 Tzu-ping Chung . All rights reserved.
//

#import <Cocoa/Cocoa.h>

/** The file that a symbolic link or a Finder alias stands for. */
extern NSURL *MPURLByResolvingLinks(NSURL *url);


@interface NSDocumentController (Document)

- (__kindof NSDocument *)createNewEmptyDocumentForURL:(NSURL *)url
        display:(BOOL)display error:(NSError * __autoreleasing *)error;

/** Open a file, or the target of a link, which AppKit refuses to open. */
- (void)openFileAtURL:(NSURL *)url
    completionHandler:(void (^)(NSDocument *document, BOOL wasOpen,
                                NSError *error))handler;

@end
