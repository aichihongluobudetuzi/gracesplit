#import <UIKit/UIKit.h>

extern NSString *const PSEnabledKey;
extern NSString *const PSIconImageKey;

@class PSSpecifier;

@interface PSTableCell : UITableViewCell
@property (nonatomic, retain) PSSpecifier *specifier;
- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier specifier:(PSSpecifier *)specifier;
- (void)refreshCellContentsWithSpecifier:(PSSpecifier *)specifier;
- (void)setCellEnabled:(BOOL)enabled;
- (void)setValue:(id)value;
@end

@interface PSSwitchTableCell : PSTableCell
@end

@interface PSSpecifier : NSObject
@property (nonatomic, assign) NSInteger cellType;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) SEL buttonAction;
+ (instancetype)groupSpecifierWithName:(NSString *)name;
+ (instancetype)preferenceSpecifierNamed:(NSString *)name target:(id)target set:(SEL)set get:(SEL)get detail:(Class)detail cell:(NSInteger)cell edit:(Class)edit;
- (id)propertyForKey:(NSString *)key;
- (void)setProperty:(id)property forKey:(NSString *)key;
- (NSDictionary *)titleDictionary;
- (id)performGetter;
- (void)performSetterWithValue:(id)value;
@end

@interface PSListController : UIViewController <UITableViewDataSource, UITableViewDelegate> {
    NSMutableArray *_specifiers;
}
@property (nonatomic, retain) NSMutableArray *specifiers;
- (NSMutableArray *)loadSpecifiersFromPlistName:(NSString *)plistName target:(id)target;
- (PSSpecifier *)specifierAtIndexPath:(NSIndexPath *)indexPath;
- (PSTableCell *)cachedCellForSpecifier:(PSSpecifier *)specifier;
- (void)reloadSpecifiers;
- (void)reloadSpecifier:(PSSpecifier *)specifier animated:(BOOL)animated;
- (id)readPreferenceValue:(PSSpecifier *)specifier;
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier;
@end
