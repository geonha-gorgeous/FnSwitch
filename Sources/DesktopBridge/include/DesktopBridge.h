#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// The caller is responsible for running these operations on the main thread.
NSArray<NSDictionary<NSString *, id> *> * _Nullable FSDesktopDisplays(void);
BOOL FSChangeDesktop(NSString *display, uint64_t source, uint64_t destination);

NS_ASSUME_NONNULL_END
