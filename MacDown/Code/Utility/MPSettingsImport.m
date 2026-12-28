//
//  MPSettingsImport.m
//  MacDown
//

#import "MPSettingsImport.h"
#import "MPGlobals.h"
#import "MPUtilities.h"

NSString * const kMPOriginalApplicationName = @"MacDown";
NSString * const kMPOriginalBundleIdentifier = @"com.uranusjr.macdown";

NSDictionary *MPImportablePreferences(NSDictionary *preferences)
{
    if (!preferences[@"firstVersionInstalled"])
        return nil;

    NSArray *skippedKeys = @[
        @"firstVersionInstalled", @"latestVersionInstalled",
        @"updateIncludesPreReleases",
        kMPFilesToOpenKey, kMPPipedContentFileToOpen,
    ];
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    for (NSString *key in preferences)
    {
        // The "SU" prefix belongs to Sparkle.
        if ([skippedKeys containsObject:key] || [key hasPrefix:@"SU"]
                || [key hasPrefix:@"NSWindow Frame SU"])
            continue;
        result[key] = preferences[key];
    }
    return [result copy];
}

BOOL MPImportPreferences(NSString *domain, NSUserDefaults *defaults)
{
    NSDictionary *preferences = MPImportablePreferences(
        [[NSUserDefaults standardUserDefaults] persistentDomainForName:domain]);
    for (NSString *key in preferences)
        [defaults setObject:preferences[key] forKey:key];
    return preferences != nil;
}

void MPImportDataFiles(NSString *source, NSString *target)
{
    NSFileManager *manager = [NSFileManager defaultManager];
    for (NSString *key in @[kMPStylesDirectoryName, kMPThemesDirectoryName])
    {
        NSString *from = [source stringByAppendingPathComponent:key];
        NSString *to = [target stringByAppendingPathComponent:key];
        for (NSString *name in [manager contentsOfDirectoryAtPath:from
                                                            error:NULL])
        {
            NSString *path = [from stringByAppendingPathComponent:name];

            // MacDown 0.7.3 installs an empty GitHub-2017.css.
            NSDictionary *attributes =
                [manager attributesOfItemAtPath:path error:NULL];
            BOOL empty = [attributes.fileType isEqual:NSFileTypeRegular]
                && attributes.fileSize == 0;
            if (empty || [name hasPrefix:@"."])
                continue;

            // This fails, as intended, if the target already exists.
            [manager copyItemAtPath:path
                             toPath:[to stringByAppendingPathComponent:name]
                              error:NULL];
        }
    }
}
