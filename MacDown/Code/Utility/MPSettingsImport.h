//
//  MPSettingsImport.h
//  MacDown
//

#import <Foundation/Foundation.h>

// The original MacDown, whose settings are read on first launch.
extern NSString * const kMPOriginalApplicationName;
extern NSString * const kMPOriginalBundleIdentifier;

extern NSDictionary *MPImportablePreferences(NSDictionary *preferences);
extern BOOL MPImportPreferences(NSString *domain, NSUserDefaults *defaults);
extern void MPImportDataFiles(NSString *source, NSString *target);
