#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <dlfcn.h>

typedef void (*nativeInit_t)(uint64_t hash);
typedef void (*nativePush64_t)(uint64_t val);
typedef uint64_t* (*nativeCall_t)(void);

static nativeInit_t shv_nativeInit = NULL;
static nativePush64_t shv_nativePush64 = NULL;
static nativeCall_t shv_nativeCall = NULL;

static void InitScriptHook(void) {
    if (!shv_nativeInit) {
        shv_nativeInit = (nativeInit_t)dlsym(RTLD_DEFAULT, "nativeInit");
        shv_nativePush64 = (nativePush64_t)dlsym(RTLD_DEFAULT, "nativePush64");
        shv_nativeCall = (nativeCall_t)dlsym(RTLD_DEFAULT, "nativeCall");
    }
}

static void SpawnVehicleByName(NSString *modelName) {
    InitScriptHook();
    if (!shv_nativeInit || !shv_nativePush64 || !shv_nativeCall) return;

    const char *str = [modelName UTF8String];
    shv_nativeInit(0xD24D37CC275948CC); // GET_HASH_KEY
    shv_nativePush64((uint64_t)str);
    uint32_t hash = *(uint32_t *)shv_nativeCall();

    shv_nativeInit(0x963D27A58DF860AC); // REQUEST_MODEL
    shv_nativePush64(hash);
    shv_nativeCall();

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        shv_nativeInit(0xD80958FC74E988A6); // PLAYER_PED_ID
        int ped = *(int *)shv_nativeCall();

        shv_nativeInit(0x3FEF770D40960D5A); // GET_ENTITY_COORDS
        shv_nativePush64(ped);
        shv_nativePush64(1);
        float *coords = (float *)shv_nativeCall();
        float x = coords[0], y = coords[2], z = coords[4];

        shv_nativeInit(0xAF35D0D2583051B0); // CREATE_VEHICLE
        shv_nativePush64(hash);
        uint64_t ux = 0, uy = 0, uz = 0, uh = 0;
        *(float *)&ux = x + 2.0f;
        *(float *)&uy = y + 2.0f;
        *(float *)&uz = z;
        shv_nativePush64(ux); shv_nativePush64(uy); shv_nativePush64(uz); shv_nativePush64(uh);
        shv_nativePush64(1); shv_nativePush64(0); shv_nativePush64(0);
        int veh = *(int *)shv_nativeCall();

        shv_nativeInit(0xF75B0D629E1C063D); // SET_PED_INTO_VEHICLE
        shv_nativePush64(ped);
        shv_nativePush64(veh);
        shv_nativePush64(-1);
        shv_nativeCall();
    });
}

// =========================================================================
// لێرەدا تەنها ئەو ئۆتۆمبێلانە بنووسە کە خۆت دەتەوێت لەناو Spawn دەربکەون
// =========================================================================
static NSArray<NSDictionary *> *GetCustomVehicles(void) {
    return @[
        // @{@"name": @"BMW M5", @"model": @"bmwm5"},
    ];
}

// پشکنینی ڕیزەکانی منیوی لای چەپ (تەنها Spawn و GTA Online ڕێگەپێدراون)
static BOOL IsAllowedSidebarTitle(NSString *text) {
    if (!text || text.length == 0) return NO;
    NSString *clean = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return ([clean localizedCaseInsensitiveCompare:@"Spawn"] == NSOrderedSame ||
            [clean localizedCaseInsensitiveCompare:@"GTA Online"] == NSOrderedSame);
}

// پشکنین ئایا ئەم شاشەیە منیوی جادووییەکەی VPORTـە یان نا
static BOOL ViewContainsMagicMenu(UIView *view) {
    if (!view) return NO;
    if ([view isKindOfClass:[UILabel class]]) {
        NSString *t = ((UILabel *)view).text ?: @"";
        if ([t localizedCaseInsensitiveContainsString:@"Spawn a vehicle"] ||
            [t localizedCaseInsensitiveCompare:@"GTA Online"] == NSOrderedSame) {
            return YES;
        }
    }
    for (UIView *sub in view.subviews) {
        if (ViewContainsMagicMenu(sub)) return YES;
    }
    return NO;
}

static BOOL IsVPortSpawnVehicleTable(UITableView *tableView) {
    UIResponder *resp = tableView;
    while (resp) {
        if ([resp isKindOfClass:[UIViewController class]]) {
            UIViewController *vc = (UIViewController *)resp;
            for (UIView *sub in vc.view.subviews) {
                if ([sub isKindOfClass:[UILabel class]]) {
                    NSString *lbl = ((UILabel *)sub).text ?: @"";
                    if ([lbl localizedCaseInsensitiveContainsString:@"Spawn a vehicle"]) return YES;
                }
            }
        }
        resp = resp.nextResponder;
    }
    return NO;
}

static BOOL IsVPortMagicSidebarTable(UITableView *tableView) {
    if (IsVPortSpawnVehicleTable(tableView)) return NO;
    UIResponder *resp = tableView;
    while (resp) {
        if ([resp isKindOfClass:[UIViewController class]]) {
            if (ViewContainsMagicMenu(((UIViewController *)resp).view)) return YES;
        }
        resp = resp.nextResponder;
    }
    return NO;
}

// هۆککردنی ژمارەی بەشەکان
static NSInteger (*orig_numberOfSections)(id, SEL, UITableView *);
static NSInteger hook_numberOfSections(id self, SEL _cmd, UITableView *tableView) {
    if (IsVPortSpawnVehicleTable(tableView)) return 1;
    return orig_numberOfSections(self, _cmd, tableView);
}

// هۆککردنی ژمارەی ڕیزەکان
static NSInteger (*orig_numberOfRows)(id, SEL, UITableView *, NSInteger);
static NSInteger hook_numberOfRows(id self, SEL _cmd, UITableView *tableView, NSInteger section) {
    if (IsVPortSpawnVehicleTable(tableView)) {
        return GetCustomVehicles().count;
    }
    return orig_numberOfRows(self, _cmd, tableView, section);
}

// هۆککردنی بەرزی ڕیزەکان: هەر بەشێکی تر جگە لە Spawn و GTA Online بەرزییەکەی دەکرێتە 0 و دەشاردرێتەوە
static CGFloat (*orig_heightForRow)(id, SEL, UITableView *, NSIndexPath *);
static CGFloat hook_heightForRow(id self, SEL _cmd, UITableView *tableView, NSIndexPath *indexPath) {
    if (IsVPortMagicSidebarTable(tableView)) {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        if (cell) {
            BOOL allowed = NO;
            for (UIView *v in cell.contentView.subviews) {
                if ([v isKindOfClass:[UILabel class]] && IsAllowedSidebarTitle(((UILabel *)v).text)) {
                    allowed = YES;
                }
            }
            if (!allowed && cell.textLabel && IsAllowedSidebarTitle(cell.textLabel.text)) {
                allowed = YES;
            }
            if (!allowed) return 0.0f;
        }
    }
    if (orig_heightForRow) return orig_heightForRow(self, _cmd, tableView, indexPath);
    return 44.0f;
}

// هۆککردنی خانەکان (Cells)
static UITableViewCell *(*orig_cellForRow)(id, SEL, UITableView *, NSIndexPath *);
static UITableViewCell *hook_cellForRow(id self, SEL _cmd, UITableView *tableView, NSIndexPath *indexPath) {
    if (IsVPortSpawnVehicleTable(tableView)) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"CustomSpawnCell"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"CustomSpawnCell"];
            cell.backgroundColor = [UIColor clearColor];
            cell.textLabel.textColor = [UIColor whiteColor];
            cell.detailTextLabel.textColor = [UIColor lightGrayColor];
        }
        NSDictionary *car = GetCustomVehicles()[indexPath.row];
        cell.textLabel.text = car[@"name"];
        cell.detailTextLabel.text = car[@"model"];
        return cell;
    }

    UITableViewCell *cell = orig_cellForRow(self, _cmd, tableView, indexPath);
    if (IsVPortMagicSidebarTable(tableView)) {
        BOOL allowed = NO;
        for (UIView *v in cell.contentView.subviews) {
            if ([v isKindOfClass:[UILabel class]] && IsAllowedSidebarTitle(((UILabel *)v).text)) {
                allowed = YES;
            }
        }
        if (cell.textLabel && IsAllowedSidebarTitle(cell.textLabel.text)) {
            allowed = YES;
        }
        cell.hidden = !allowed;
        cell.userInteractionEnabled = allowed;
    }
    return cell;
}

// هۆککردنی کلیککردن لەسەر لیستەکان
static void (*orig_didSelectRow)(id, SEL, UITableView *, NSIndexPath *);
static void hook_didSelectRow(id self, SEL _cmd, UITableView *tableView, NSIndexPath *indexPath) {
    if (IsVPortSpawnVehicleTable(tableView)) {
        [tableView deselectRowAtIndexPath:indexPath animated:YES];
        NSArray *cars = GetCustomVehicles();
        if (indexPath.row < cars.count) {
            SpawnVehicleByName(cars[indexPath.row][@"model"]);
        }
        return;
    }
    if (IsVPortMagicSidebarTable(tableView)) {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        if (cell && cell.hidden) return;
    }
    orig_didSelectRow(self, _cmd, tableView, indexPath);
}

// شاردنەوەی خانەی گەڕان (Search Bar) و دوگمە زیادەکانی ناو منیوەکە
static void CleanMagicUIViews(UIView *root) {
    if (!root) return;
    if (ViewContainsMagicMenu(root)) {
        for (UIView *sub in root.subviews) {
            if ([sub isKindOfClass:[UISearchBar class]] || [sub isKindOfClass:[UITextField class]]) {
                sub.hidden = YES;
            }
            if ([sub isKindOfClass:[UIButton class]]) {
                UIButton *btn = (UIButton *)sub;
                NSString *t = btn.currentTitle ?: @"";
                if (t.length > 0 && !IsAllowedSidebarTitle(t)) {
                    btn.hidden = YES;
                }
            }
            CleanMagicUIViews(sub);
        }
    }
}

__attribute__((constructor))
static void SetupFullMagicCleaner(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        int numClasses = objc_getClassList(NULL, 0);
        Class *classes = (Class *)malloc(sizeof(Class) * numClasses);
        numClasses = objc_getClassList(classes, numClasses);
        for (int i = 0; i < numClasses; i++) {
            Class cls = classes[i];
            if (class_conformsToProtocol(cls, @protocol(UITableViewDataSource))) {
                Method mRows = class_getInstanceMethod(cls, @selector(tableView:numberOfRowsInSection:));
                if (mRows && !orig_numberOfRows) {
                    orig_numberOfRows = (void *)method_getImplementation(mRows);
                    method_setImplementation(mRows, (IMP)hook_numberOfRows);
                }
                Method mSec = class_getInstanceMethod(cls, @selector(numberOfSectionsInTableView:));
                if (mSec && !orig_numberOfSections) {
                    orig_numberOfSections = (void *)method_getImplementation(mSec);
                    method_setImplementation(mSec, (IMP)hook_numberOfSections);
                }
                Method mCell = class_getInstanceMethod(cls, @selector(tableView:cellForRowAtIndexPath:));
                if (mCell && !orig_cellForRow) {
                    orig_cellForRow = (void *)method_getImplementation(mCell);
                    method_setImplementation(mCell, (IMP)hook_cellForRow);
                }
            }
            if (class_conformsToProtocol(cls, @protocol(UITableViewDelegate))) {
                Method mSelect = class_getInstanceMethod(cls, @selector(tableView:didSelectRowAtIndexPath:));
                if (mSelect && !orig_didSelectRow) {
                    orig_didSelectRow = (void *)method_getImplementation(mSelect);
                    method_setImplementation(mSelect, (IMP)hook_didSelectRow);
                }
                Method mHeight = class_getInstanceMethod(cls, @selector(tableView:heightForRowAtIndexPath:));
                if (mHeight && !orig_heightForRow) {
                    orig_heightForRow = (void *)method_getImplementation(mHeight);
                    method_setImplementation(mHeight, (IMP)hook_heightForRow);
                }
            }
        }
        free(classes);

        [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer * _Nonnull timer) {
            for (UIWindow *win in [UIApplication sharedApplication].windows) {
                CleanMagicUIViews(win);
            }
        }];
    });
}
