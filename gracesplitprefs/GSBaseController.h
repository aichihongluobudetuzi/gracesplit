#import "Preferences.h"

@interface GSBaseController : PSListController
- (NSString *)plistName;
- (void)applyIconsToSpecifiers:(NSArray *)specifiers;
@end
