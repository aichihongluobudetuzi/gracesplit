#import "GSBaseController.h"

@interface GraceSplitListController : GSBaseController
- (BOOL)gs_switchOn:(NSString *)key;
- (NSArray *)gs_applyDependencies;
- (void)resetAll:(PSSpecifier *)specifier;
@end
