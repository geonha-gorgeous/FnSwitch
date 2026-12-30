#import "DesktopBridge.h"
#import <dlfcn.h>
#import <objc/runtime.h>

// All private dependencies are optional. Resolve them only when desktops are used.
// Declare selectors without linking the application against private frameworks.
@interface NSObject (FSDesktopOperations)
- (instancetype)initWithSpaces:(NSArray<NSNumber *> *)spaces;
- (instancetype)initWithDisplayIdentifier:(NSString *)display spaceID:(uint64_t)space;
- (void)performAsynchronousBridgedWindowManagementOperation:(id)operation;
@end

static int32_t (*mainConnection)(void);
static CFArrayRef (*copyDisplays)(int32_t);
static uint64_t (*currentSpace)(int32_t, CFStringRef);
static Class showClass, hideClass, selectClass;
static id manager;

static BOOL hasSignature(Class cls, SEL selector, const char *types) {
    Method method = class_getInstanceMethod(cls, selector);
    return method && !strcmp(method_getTypeEncoding(method), types);
}

static BOOL loadBridge(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *sky = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY);
        void *wm = dlopen("/System/Library/PrivateFrameworks/WindowManagement.framework/WindowManagement", RTLD_LAZY);
        if (!sky || !wm) return;

        mainConnection = dlsym(sky, "SLSMainConnectionID");
        copyDisplays = dlsym(sky, "SLSCopyManagedDisplaySpaces");
        currentSpace = dlsym(sky, "SLSManagedDisplayGetCurrentSpace");
        if (!mainConnection || !copyDisplays || !currentSpace) return;

        Class client = NSClassFromString(@"WMClientWindowManager");
        showClass = NSClassFromString(@"SLSBridgedShowSpacesOperation");
        hideClass = NSClassFromString(@"SLSBridgedHideSpacesOperation");
        selectClass = NSClassFromString(@"SLSBridgedManagedDisplaySetCurrentSpaceOperation");
        if (!hasSignature(client, @selector(performAsynchronousBridgedWindowManagementOperation:), "v24@0:8@16") ||
            !hasSignature(showClass, @selector(initWithSpaces:), "@24@0:8@16") ||
            !hasSignature(hideClass, @selector(initWithSpaces:), "@24@0:8@16") ||
            !hasSignature(selectClass, @selector(initWithDisplayIdentifier:spaceID:), "@32@0:8@16Q24")) return;
        @try {
            manager = [client new];
        } @catch (NSException *exception) {
            manager = nil;
        }
    });
    return manager != nil;
}

NSArray<NSDictionary<NSString *, id> *> *FSDesktopDisplays(void) {
    if (!loadBridge()) return nil;
    @try {
        NSArray *snapshot = CFBridgingRelease(copyDisplays(mainConnection()));
        return [snapshot isKindOfClass:NSArray.class] ? snapshot : nil;
    } @catch (NSException *exception) {
        return nil;
    }
}

static NSArray *operations(NSString *display, uint64_t from, uint64_t to) {
    id show = [[showClass alloc] initWithSpaces:@[@(to)]];
    id select = [[selectClass alloc] initWithDisplayIdentifier:display spaceID:to];
    id hide = [[hideClass alloc] initWithSpaces:@[@(from)]];
    return show && select && hide ? @[show, select, hide] : nil;
}

BOOL FSChangeDesktop(NSString *display, uint64_t source, uint64_t destination) {
    if (!display.length || !source || !destination || source == destination || !loadBridge()) return NO;
    NSArray *restore = nil;
    @try {
        // Prepare the entire request before touching the display. Only its previous Space is hidden.
        NSArray *change = operations(display, source, destination);
        NSArray *reverse = operations(display, destination, source);
        if (!change || !reverse || currentSpace(mainConnection(), (__bridge CFStringRef)display) != source) return NO;
        restore = reverse;
        for (id operation in change) {
            [manager performAsynchronousBridgedWindowManagementOperation:operation];
        }
        return YES;
    } @catch (NSException *exception) {
        @try {
            for (id operation in restore) {
                [manager performAsynchronousBridgedWindowManagementOperation:operation];
            }
        } @catch (NSException *restoreException) {
            return NO;
        }
        return NO;
    }
}
