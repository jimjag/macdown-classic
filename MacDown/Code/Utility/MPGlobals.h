//
//  MPGlobals.h
//  MacDown
//
//  Created by Tzu-ping Chung on 02/12.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//

#import "version.h"

// These should match the main bundle's values.
static NSString * const kMPApplicationName = @"MacDown Classic";

#ifdef DEBUG
static NSString * const kMPApplicationBundleIdentifier =
    @"io.github.jimjag.macdown-classic-debug";
#else
static NSString * const kMPApplicationBundleIdentifier =
    @"io.github.jimjag.macdown-classic";
#endif

static NSString * const kMPApplicationSuiteName =
    @"io.github.jimjag.macdown-classic";

static NSString * const MPCommandInstallationPath =
    @"/usr/local/bin/macdown-classic";
static NSString * const kMPCommandName = @"macdown-classic";

static NSString * const kMPHelpKey = @"help";
static NSString * const kMPVersionKey = @"version";

static NSString * const kMPFilesToOpenKey = @"filesToOpenOnNextLaunch";
static NSString * const kMPPipedContentFileToOpen = @"pipedContentFileToOpenOnNextLaunch";
