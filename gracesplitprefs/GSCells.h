#import "Preferences.h"

@interface GSSwitchCell : PSSwitchTableCell
@end

@interface GSLinkListCell : PSTableCell {
    UILabel *_valueLabel;
    UIImageView *_chevron;
    UIView *_accessory;
}
@end

@interface GSSegmentCell : PSTableCell {
    UISegmentedControl *_seg;
}
@end
