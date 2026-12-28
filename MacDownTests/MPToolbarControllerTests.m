//
//  MPToolbarControllerTests.m
//  MacDown
//

#import <XCTest/XCTest.h>
#import <objc/runtime.h>
#import "MPToolbarController.h"

@interface MPToolbarController (Testing)
- (void)selectedToolbarItemGroupItem:(NSSegmentedControl *)sender;
@end


@interface MPToolbarActionRecorder : NSObject
@property (copy) NSString *action;
@property (strong) id sender;
@end

@implementation MPToolbarActionRecorder
@end


@interface MPToolbarControllerTests : XCTestCase
@property (strong) MPToolbarController *controller;
@property (strong) NSToolbar *toolbar;
@end


@implementation MPToolbarControllerTests

- (void)setUp
{
    [super setUp];
    self.controller = [[MPToolbarController alloc] init];
    self.toolbar = [[NSToolbar alloc] initWithIdentifier:@"test"];
}

- (void)testDefaultItemIdentifiers
{
    NSString *flexible = NSToolbarFlexibleSpaceItemIdentifier;
    NSArray *expected = @[
        @"indent-group", @"text-formatting-group", @"heading-group", flexible,
        @"list-group", flexible, @"blockquote", @"code", flexible, @"link",
        @"image", flexible, @"copy-html", flexible, @"layout",
    ];
    XCTAssertEqualObjects(
        [self.controller toolbarDefaultItemIdentifiers:self.toolbar], expected);
}

- (void)testGroupSegmentsSendActionToDocument
{
    MPToolbarActionRecorder *recorder = [[MPToolbarActionRecorder alloc] init];
    self.controller.document = (id)recorder;

    NSUInteger segments = 0;
    for (NSString *identifier in
         [self.controller toolbarAllowedItemIdentifiers:self.toolbar])
    {
        NSToolbarItem *item = [self.controller toolbar:self.toolbar
                                 itemForItemIdentifier:identifier
                             willBeInsertedIntoToolbar:NO];
        if (![item isKindOfClass:[NSToolbarItemGroup class]])
            continue;

        NSSegmentedControl *control = (id)item.view;
        // A momentary control ignores a selection made in code.
        control.trackingMode = NSSegmentSwitchTrackingSelectOne;
        XCTAssertEqual(control.target, self.controller);
        XCTAssertEqual(
            control.action, @selector(selectedToolbarItemGroupItem:));

        NSArray *subitems = ((NSToolbarItemGroup *)item).subitems;
        for (NSUInteger i = 0; i < subitems.count; i++)
        {
            NSToolbarItem *subitem = subitems[i];
            NSString *action = NSStringFromSelector(subitem.action);
            XCTAssertNotNil(action);
            IMP imp = imp_implementationWithBlock(
                ^(MPToolbarActionRecorder *target, id sender) {
                    target.action = action;
                    target.sender = sender;
                });
            class_addMethod(
                [MPToolbarActionRecorder class], subitem.action, imp, "v@:@");

            recorder.action = nil;
            recorder.sender = nil;
            control.selectedSegment = i;
            [self.controller selectedToolbarItemGroupItem:control];
            XCTAssertEqualObjects(recorder.action, action);
            XCTAssertEqual(recorder.sender, subitem);
            segments++;
        }
    }
    XCTAssertEqual(segments, 10);
}

@end
