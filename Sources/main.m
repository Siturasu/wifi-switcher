#import <AppKit/AppKit.h>
#import <CoreWLAN/CoreWLAN.h>
#import <Security/Security.h>

static NSString * const AppBundleIdentifier = @"io.github.siturasu.wifi-switcher";
static NSString * const TargetSSID = @"YOUR_WIFI_SSID";

@interface AppDelegate : NSObject <NSApplicationDelegate>
@property(nonatomic, assign) BOOL connecting;
@property(nonatomic, strong) NSStatusItem *statusItem;
@property(nonatomic, strong) NSMenuItem *statusMenuItem;
@end

@implementation AppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [self configureStatusItem];
}

- (void)configureStatusItem {
    self.statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSSquareStatusItemLength];

    NSStatusBarButton *button = self.statusItem.button;
    if (button != nil) {
        NSImage *image = [NSImage imageWithSystemSymbolName:@"wifi"
                                  accessibilityDescription:@"Wi-Fi Switcher"];
        image.template = YES;
        button.image = image;
        button.toolTip = @"Wi-Fi Switcher";
    }

    NSMenu *menu = [[NSMenu alloc] init];
    self.statusMenuItem = [[NSMenuItem alloc] initWithTitle:@"상태: 연결할 지점을 선택하세요"
                                                     action:nil
                                              keyEquivalent:@""];
    self.statusMenuItem.enabled = NO;
    [menu addItem:self.statusMenuItem];
    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *locationOneItem = [[NSMenuItem alloc] initWithTitle:@"장소 1 Wi-Fi 연결"
                                                              action:@selector(connectLocationOne:)
                                                       keyEquivalent:@"1"];
    locationOneItem.target = self;
    [menu addItem:locationOneItem];

    NSMenuItem *locationTwoItem = [[NSMenuItem alloc] initWithTitle:@"장소 2 Wi-Fi 연결"
                                                         action:@selector(connectLocationTwo:)
                                                  keyEquivalent:@"2"];
    locationTwoItem.target = self;
    [menu addItem:locationTwoItem];
    [menu addItem:[NSMenuItem separatorItem]];

    NSMenu *passwordMenu = [[NSMenu alloc] init];
    NSMenuItem *locationOnePasswordItem = [[NSMenuItem alloc] initWithTitle:@"장소 1 비밀번호 설정/변경…"
                                                                      action:@selector(setLocationOnePassword:)
                                                               keyEquivalent:@""];
    locationOnePasswordItem.target = self;
    [passwordMenu addItem:locationOnePasswordItem];

    NSMenuItem *locationTwoPasswordItem = [[NSMenuItem alloc] initWithTitle:@"장소 2 비밀번호 설정/변경…"
                                                                 action:@selector(setLocationTwoPassword:)
                                                          keyEquivalent:@""];
    locationTwoPasswordItem.target = self;
    [passwordMenu addItem:locationTwoPasswordItem];

    NSMenuItem *passwordRootItem = [[NSMenuItem alloc] initWithTitle:@"비밀번호 관리"
                                                              action:nil
                                                       keyEquivalent:@""];
    passwordRootItem.submenu = passwordMenu;
    [menu addItem:passwordRootItem];

    NSMenuItem *helpItem = [[NSMenuItem alloc] initWithTitle:@"사용 방법"
                                                     action:@selector(showHelp:)
                                              keyEquivalent:@""];
    helpItem.target = self;
    [menu addItem:helpItem];
    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *quitItem = [[NSMenuItem alloc] initWithTitle:@"종료"
                                                     action:@selector(terminate:)
                                              keyEquivalent:@"q"];
    quitItem.target = NSApp;
    [menu addItem:quitItem];

    self.statusItem.menu = menu;
}

- (void)connectLocationOne:(id)sender {
    [self connectWithAccount:@"locationOne" displayName:@"장소 1"];
}

- (void)connectWithAccount:(NSString *)account displayName:(NSString *)displayName {
    if (self.connecting) {
        return;
    }

    NSError *passwordError = nil;
    NSString *password = [self readPasswordForAccount:account error:&passwordError];
    if (passwordError != nil) {
        [self showErrorWithTitle:@"비밀번호를 불러오지 못했습니다"
                          detail:passwordError.localizedDescription];
        return;
    }

    if (password == nil) {
        password = [self promptForPasswordWithDisplayName:displayName];
        if (password == nil) {
            return;
        }

        NSError *saveError = nil;
        if (![self savePassword:password account:account displayName:displayName error:&saveError]) {
            [self showErrorWithTitle:@"비밀번호를 저장하지 못했습니다"
                              detail:saveError.localizedDescription];
            return;
        }
    }

    self.connecting = YES;
    [self setStatus:[NSString stringWithFormat:@"상태: %@ 연결 중…", displayName]];

    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSDictionary<NSString *, id> *result = [weakSelf runConnectionWithPassword:password
                                                                        displayName:displayName];

        dispatch_async(dispatch_get_main_queue(), ^{
            AppDelegate *strongSelf = weakSelf;
            if (strongSelf == nil) {
                return;
            }

            strongSelf.connecting = NO;
            BOOL succeeded = [result[@"succeeded"] boolValue];
            if (succeeded) {
                [strongSelf setStatus:[NSString stringWithFormat:@"상태: %@ 연결 완료", displayName]];
            } else {
                [strongSelf setStatus:[NSString stringWithFormat:@"상태: %@ 연결 실패", displayName]];
                [strongSelf showErrorWithTitle:[NSString stringWithFormat:@"%@ Wi-Fi에 연결하지 못했습니다", displayName]
                                        detail:result[@"message"]];
            }
        });
    });
}

- (void)connectLocationTwo:(id)sender {
    [self connectWithAccount:@"locationTwo" displayName:@"장소 2"];
}

- (NSDictionary *)keychainQueryForAccount:(NSString *)account {
    return @{
        (__bridge id)kSecAttrAccount: account,
        (__bridge id)kSecAttrService: AppBundleIdentifier,
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword
    };
}

- (NSString *)keychainErrorMessageForStatus:(OSStatus)status {
    CFStringRef messageRef = SecCopyErrorMessageString(status, NULL);
    NSString *message = CFBridgingRelease(messageRef);
    return message ?: @"알 수 없는 오류";
}

- (NSString *)promptForPasswordWithDisplayName:(NSString *)displayName {
    [NSApp activateIgnoringOtherApps:YES];

    NSAlert *alert = [[NSAlert alloc] init];
    alert.alertStyle = NSAlertStyleInformational;
    alert.messageText = [NSString stringWithFormat:@"%@ Wi-Fi 비밀번호", displayName];
    alert.informativeText = @"입력한 비밀번호는 Mac 키체인에만 저장됩니다.";
    [alert addButtonWithTitle:@"저장"];
    [alert addButtonWithTitle:@"취소"];

    NSSecureTextField *passwordField = [[NSSecureTextField alloc]
        initWithFrame:NSMakeRect(0, 0, 300, 24)];
    passwordField.placeholderString = @"비밀번호 입력";
    alert.accessoryView = passwordField;
    alert.window.initialFirstResponder = passwordField;

    if ([alert runModal] != NSAlertFirstButtonReturn) {
        return nil;
    }

    NSString *password = passwordField.stringValue;
    if (password.length == 0) {
        [self showErrorWithTitle:@"비밀번호를 저장하지 않았습니다"
                          detail:@"비밀번호를 입력한 뒤 다시 시도해주세요."];
        return nil;
    }

    return password;
}

- (NSString *)readPasswordForAccount:(NSString *)account error:(NSError **)error {
    NSMutableDictionary *query = [[self keychainQueryForAccount:account] mutableCopy];
    query[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
    query[(__bridge id)kSecReturnData] = @YES;

    CFTypeRef resultRef = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &resultRef);
    if (status == errSecItemNotFound) {
        return nil;
    }

    if (status != errSecSuccess) {
        if (error != NULL) {
            NSString *detail = [self keychainErrorMessageForStatus:status];
            *error = [NSError errorWithDomain:AppBundleIdentifier
                                         code:status
                                     userInfo:@{NSLocalizedDescriptionKey:
                                                    [NSString stringWithFormat:@"키체인 오류(%d): %@", (int)status, detail]}];
        }
        if (resultRef != NULL) {
            CFRelease(resultRef);
        }
        return nil;
    }

    NSData *data = CFBridgingRelease(resultRef);
    NSString *password = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (password == nil && error != NULL) {
        *error = [NSError errorWithDomain:AppBundleIdentifier
                                     code:errSecDecode
                                 userInfo:@{NSLocalizedDescriptionKey: @"저장된 비밀번호를 읽을 수 없습니다."}];
    }
    return password;
}

- (NSDictionary<NSString *, id> *)runConnectionWithPassword:(NSString *)password
                                                 displayName:(NSString *)displayName {
    CWInterface *interface = [[CWWiFiClient sharedWiFiClient] interface];
    NSString *interfaceName = interface.interfaceName;
    if (interfaceName.length == 0) {
        return @{
            @"message": @"Mac의 Wi-Fi 장치를 찾지 못했습니다. Wi-Fi를 켠 뒤 다시 시도해주세요.",
            @"succeeded": @NO
        };
    }

    NSTask *task = [[NSTask alloc] init];
    NSPipe *outputPipe = [NSPipe pipe];
    NSPipe *errorPipe = [NSPipe pipe];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/sbin/networksetup"];
    task.arguments = @[@"-setairportnetwork", interfaceName, TargetSSID, password];
    task.standardOutput = outputPipe;
    task.standardError = errorPipe;

    NSError *launchError = nil;
    if (![task launchAndReturnError:&launchError]) {
        return @{
            @"message": [NSString stringWithFormat:@"Wi-Fi 전환 명령을 실행하지 못했습니다: %@",
                                                     launchError.localizedDescription],
            @"succeeded": @NO
        };
    }

    [task waitUntilExit];

    NSData *outputData = [outputPipe.fileHandleForReading readDataToEndOfFile];
    NSData *errorData = [errorPipe.fileHandleForReading readDataToEndOfFile];
    NSString *standardOutput = [[[NSString alloc] initWithData:outputData encoding:NSUTF8StringEncoding]
        stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
    NSString *standardError = [[[NSString alloc] initWithData:errorData encoding:NSUTF8StringEncoding]
        stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";

    if (task.terminationStatus != 0) {
        NSMutableArray<NSString *> *details = [NSMutableArray array];
        if (standardError.length > 0) {
            [details addObject:standardError];
        }
        if (standardOutput.length > 0) {
            [details addObject:standardOutput];
        }

        NSString *message = [details componentsJoinedByString:@"\n"];
        if (message.length == 0) {
            message = [NSString stringWithFormat:
                @"Wi-Fi가 켜져 있는지, %@이 주변에 있는지, 저장한 비밀번호가 맞는지 확인해주세요.",
                TargetSSID];
        }

        return @{@"message": message, @"succeeded": @NO};
    }

    return @{
        @"message": [NSString stringWithFormat:@"%@ 연결 완료", displayName],
        @"succeeded": @YES
    };
}

- (BOOL)savePassword:(NSString *)password
              account:(NSString *)account
          displayName:(NSString *)displayName
                error:(NSError **)error {
    NSDictionary *query = [self keychainQueryForAccount:account];
    NSData *passwordData = [password dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *updateAttributes = @{
        (__bridge id)kSecAttrLabel: [NSString stringWithFormat:@"Wi-Fi Switcher · %@", displayName],
        (__bridge id)kSecValueData: passwordData
    };

    OSStatus status = SecItemUpdate((__bridge CFDictionaryRef)query,
                                    (__bridge CFDictionaryRef)updateAttributes);
    if (status == errSecSuccess) {
        return YES;
    }

    if (status == errSecItemNotFound) {
        NSMutableDictionary *addQuery = [query mutableCopy];
        addQuery[(__bridge id)kSecAttrLabel] = [NSString stringWithFormat:@"Wi-Fi Switcher · %@", displayName];
        addQuery[(__bridge id)kSecValueData] = passwordData;
        status = SecItemAdd((__bridge CFDictionaryRef)addQuery, NULL);
        if (status == errSecSuccess) {
            return YES;
        }
    }

    if (error != NULL) {
        NSString *detail = [self keychainErrorMessageForStatus:status];
        *error = [NSError errorWithDomain:AppBundleIdentifier
                                     code:status
                                 userInfo:@{NSLocalizedDescriptionKey:
                                                [NSString stringWithFormat:@"키체인 오류(%d): %@", (int)status, detail]}];
    }
    return NO;
}

- (void)setLocationOnePassword:(id)sender {
    [self setPasswordForAccount:@"locationOne" displayName:@"장소 1"];
}

- (void)setPasswordForAccount:(NSString *)account displayName:(NSString *)displayName {
    NSString *password = [self promptForPasswordWithDisplayName:displayName];
    if (password == nil) {
        return;
    }

    NSError *saveError = nil;
    if ([self savePassword:password account:account displayName:displayName error:&saveError]) {
        [self setStatus:[NSString stringWithFormat:@"상태: %@ 비밀번호 저장 완료", displayName]];
    } else {
        [self showErrorWithTitle:@"비밀번호를 저장하지 못했습니다"
                          detail:saveError.localizedDescription];
    }
}

- (void)setStatus:(NSString *)message {
    self.statusMenuItem.title = message;
}

- (void)setLocationTwoPassword:(id)sender {
    [self setPasswordForAccount:@"locationTwo" displayName:@"장소 2"];
}

- (void)showErrorWithTitle:(NSString *)title detail:(NSString *)detail {
    [NSApp activateIgnoringOtherApps:YES];

    NSAlert *alert = [[NSAlert alloc] init];
    alert.alertStyle = NSAlertStyleWarning;
    alert.messageText = title;
    alert.informativeText = detail;
    [alert addButtonWithTitle:@"확인"];
    [alert runModal];
}

- (void)showHelp:(id)sender {
    [NSApp activateIgnoringOtherApps:YES];

    NSAlert *alert = [[NSAlert alloc] init];
    alert.alertStyle = NSAlertStyleInformational;
    alert.messageText = @"Wi-Fi Switcher";
    alert.informativeText = @"1. 현재 지점의 연결 메뉴를 선택합니다.\n"
                             "2. 처음 한 번만 비밀번호를 입력합니다.\n"
                             "3. 이후에는 지점 메뉴를 선택하면 저장된 비밀번호로 연결됩니다.\n\n"
                             "비밀번호가 변경되면 ‘비밀번호 관리’에서 다시 저장해주세요.";
    [alert addButtonWithTitle:@"확인"];
    [alert runModal];
}

@end

static int RunSelfTest(void) {
    BOOL networkSetupExists = [[NSFileManager defaultManager]
        isExecutableFileAtPath:@"/usr/sbin/networksetup"];
    NSString *interfaceName = [CWWiFiClient sharedWiFiClient].interface.interfaceName ?: @"없음";

    if (!networkSetupExists) {
        fprintf(stderr, "SELF_TEST_FAIL networksetup 없음\n");
        return 1;
    }

    printf("SELF_TEST_OK ssid=%s sites=2 interface=%s\n",
           TargetSSID.UTF8String,
           interfaceName.UTF8String);
    return 0;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc > 1 && strcmp(argv[1], "--self-test") == 0) {
            return RunSelfTest();
        }

        NSApplication *app = [NSApplication sharedApplication];
        AppDelegate *delegate = [[AppDelegate alloc] init];
        app.delegate = delegate;
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [app run];
    }
    return 0;
}
