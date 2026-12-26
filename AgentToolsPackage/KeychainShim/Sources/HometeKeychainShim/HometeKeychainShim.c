//
//  HometeKeychainShim.c
//  KeychainShim
//
//  Keychainの汎用パスワードの項目を、プロセスの中のメモリに置き換える（doc/adr/0081）。
//
//  項目はserviceとaccountの組で区別し、値（kSecValueData）を持つ。照合は、問い合わせにあるserviceとaccountだけで行い、
//  アクセスグループなどほかの属性は見ない。FirebaseAuth・App Checkの保存にはこれで足りる。
//  保存はプロセスが終わると消える。CLI・行動テストはシナリオごとにまっさらから始めるので、その方が都合がよい。
//

#include "HometeKeychainShim.h"

#include <pthread.h>
#include <stdbool.h>

// MARK: - メモリ上の項目

/// 項目（kSecAttrService・kSecAttrAccount・kSecValueDataを持つ辞書）を、足した順に並べる
static CFMutableArrayRef items;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;

static CFMutableArrayRef storedItems(void) {
    if (items == NULL) {
        items = CFArrayCreateMutable(kCFAllocatorDefault, 0, &kCFTypeArrayCallBacks);
    }
    return items;
}

static bool isGenericPassword(CFDictionaryRef query) {
    CFTypeRef itemClass = CFDictionaryGetValue(query, kSecClass);
    return itemClass != NULL && CFEqual(itemClass, kSecClassGenericPassword);
}

static bool isTrue(CFDictionaryRef query, CFStringRef key) {
    CFTypeRef value = CFDictionaryGetValue(query, key);
    return value != NULL && CFEqual(value, kCFBooleanTrue);
}

static bool isProbe(CFDictionaryRef query) {
    CFTypeRef service = CFDictionaryGetValue(query, kSecAttrService);
    return service != NULL && CFGetTypeID(service) == CFStringGetTypeID()
        && CFEqual(service, CFSTR(HOMETE_KEYCHAIN_SHIM_PROBE_SERVICE));
}

/// 問い合わせにある属性（serviceとaccount）が、項目と同じか。問い合わせに無い属性は見ない
static bool matches(CFDictionaryRef item, CFDictionaryRef query) {
    const CFStringRef keys[] = { kSecAttrService, kSecAttrAccount };
    for (size_t index = 0; index < sizeof(keys) / sizeof(keys[0]); index++) {
        CFTypeRef expected = CFDictionaryGetValue(query, keys[index]);
        if (expected == NULL) {
            continue;
        }
        CFTypeRef actual = CFDictionaryGetValue(item, keys[index]);
        if (actual == NULL || !CFEqual(actual, expected)) {
            return false;
        }
    }
    return true;
}

/// 問い合わせに合う項目の添字を、足した順に返す
static CFIndex firstMatch(CFDictionaryRef query, CFIndex from) {
    CFArrayRef all = storedItems();
    for (CFIndex index = from; index < CFArrayGetCount(all); index++) {
        if (matches(CFArrayGetValueAtIndex(all, index), query)) {
            return index;
        }
    }
    return kCFNotFound;
}

static CFDataRef copyData(CFDictionaryRef attributes) {
    CFTypeRef data = CFDictionaryGetValue(attributes, kSecValueData);
    if (data != NULL && CFGetTypeID(data) == CFDataGetTypeID()) {
        return CFDataCreateCopy(kCFAllocatorDefault, data);
    }
    return CFDataCreate(kCFAllocatorDefault, NULL, 0);
}

/// `SecItemCopyMatching`が返す1件分の値。属性を求められたら辞書、値だけなら`CFData`
static CFTypeRef copyResult(CFDictionaryRef item, CFDictionaryRef query) {
    bool returnsData = isTrue(query, kSecReturnData);
    if (!isTrue(query, kSecReturnAttributes)) {
        return returnsData ? CFRetain(CFDictionaryGetValue(item, kSecValueData)) : NULL;
    }
    CFMutableDictionaryRef result = CFDictionaryCreateMutable(
        kCFAllocatorDefault, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks
    );
    CFDictionarySetValue(result, kSecClass, kSecClassGenericPassword);
    CFDictionarySetValue(result, kSecAttrService, CFDictionaryGetValue(item, kSecAttrService));
    CFDictionarySetValue(result, kSecAttrAccount, CFDictionaryGetValue(item, kSecAttrAccount));
    if (returnsData) {
        CFDictionarySetValue(result, kSecValueData, CFDictionaryGetValue(item, kSecValueData));
    }
    return result;
}

// MARK: - 差し替え後のSecItem*

OSStatus HometeKeychainShimAdd(CFDictionaryRef attributes, CFTypeRef *result) {
    if (!isGenericPassword(attributes)) {
        return SecItemAdd(attributes, result);
    }
    if (result != NULL) {
        *result = NULL;
    }
    pthread_mutex_lock(&lock);
    CFTypeRef service = CFDictionaryGetValue(attributes, kSecAttrService);
    CFTypeRef account = CFDictionaryGetValue(attributes, kSecAttrAccount);
    // serviceとaccountの両方が同じ項目があれば重複（Keychainと同じく、無い属性は空として扱う）
    CFMutableDictionaryRef item = CFDictionaryCreateMutable(
        kCFAllocatorDefault, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks
    );
    CFDictionarySetValue(item, kSecAttrService, service != NULL ? service : CFSTR(""));
    CFDictionarySetValue(item, kSecAttrAccount, account != NULL ? account : CFSTR(""));
    OSStatus status;
    if (firstMatch(item, 0) != kCFNotFound) {
        status = errSecDuplicateItem;
    } else {
        CFDataRef data = copyData(attributes);
        CFDictionarySetValue(item, kSecValueData, data);
        CFRelease(data);
        CFArrayAppendValue(storedItems(), item);
        status = errSecSuccess;
    }
    CFRelease(item);
    pthread_mutex_unlock(&lock);
    return status;
}

OSStatus HometeKeychainShimCopyMatching(CFDictionaryRef query, CFTypeRef *result) {
    if (!isGenericPassword(query)) {
        return SecItemCopyMatching(query, result);
    }
    if (result != NULL) {
        *result = NULL;
    }
    if (isProbe(query)) {
        return errSecSuccess;
    }
    pthread_mutex_lock(&lock);
    // 件数の指定（kSecMatchLimit）が全件か数なら、本物のKeychainと同じく配列で返す。FirebaseAuthは2を指定し、
    // 項目が1件だけかを配列の要素数で確かめる。指定が無いか1件（kSecMatchLimitOne）なら、1件の値をそのまま返す
    CFTypeRef limit = CFDictionaryGetValue(query, kSecMatchLimit);
    bool returnsArray = false;
    CFIndex maxCount = 1;
    if (limit != NULL && CFEqual(limit, kSecMatchLimitAll)) {
        returnsArray = true;
        maxCount = kCFNotFound;
    } else if (limit != NULL && CFGetTypeID(limit) == CFNumberGetTypeID()) {
        returnsArray = true;
        CFNumberGetValue(limit, kCFNumberCFIndexType, &maxCount);
    }
    // 値も属性も求められていなければ、あるかどうかだけを返す（`found`は空のまま）
    CFIndex matchedCount = 0;
    CFMutableArrayRef found = CFArrayCreateMutable(kCFAllocatorDefault, 0, &kCFTypeArrayCallBacks);
    for (CFIndex index = firstMatch(query, 0); index != kCFNotFound; index = firstMatch(query, index + 1)) {
        matchedCount++;
        CFTypeRef value = copyResult(CFArrayGetValueAtIndex(storedItems(), index), query);
        if (value != NULL) {
            CFArrayAppendValue(found, value);
            CFRelease(value);
        }
        if (maxCount != kCFNotFound && matchedCount >= maxCount) {
            break;
        }
    }
    OSStatus status = matchedCount == 0 ? errSecItemNotFound : errSecSuccess;
    if (result != NULL && CFArrayGetCount(found) > 0) {
        *result = returnsArray ? CFRetain(found) : CFRetain(CFArrayGetValueAtIndex(found, 0));
    }
    CFRelease(found);
    pthread_mutex_unlock(&lock);
    return status;
}

OSStatus HometeKeychainShimUpdate(CFDictionaryRef query, CFDictionaryRef attributesToUpdate) {
    if (!isGenericPassword(query)) {
        return SecItemUpdate(query, attributesToUpdate);
    }
    pthread_mutex_lock(&lock);
    OSStatus status = errSecItemNotFound;
    CFTypeRef data = CFDictionaryGetValue(attributesToUpdate, kSecValueData);
    for (CFIndex index = firstMatch(query, 0); index != kCFNotFound; index = firstMatch(query, index + 1)) {
        status = errSecSuccess;
        if (data == NULL) {
            continue;
        }
        CFMutableDictionaryRef updated = CFDictionaryCreateMutableCopy(
            kCFAllocatorDefault, 0, CFArrayGetValueAtIndex(storedItems(), index)
        );
        CFDataRef copied = copyData(attributesToUpdate);
        CFDictionarySetValue(updated, kSecValueData, copied);
        CFArraySetValueAtIndex(storedItems(), index, updated);
        CFRelease(copied);
        CFRelease(updated);
    }
    pthread_mutex_unlock(&lock);
    return status;
}

OSStatus HometeKeychainShimDelete(CFDictionaryRef query) {
    if (!isGenericPassword(query)) {
        return SecItemDelete(query);
    }
    pthread_mutex_lock(&lock);
    OSStatus status = errSecItemNotFound;
    for (CFIndex index = firstMatch(query, 0); index != kCFNotFound; index = firstMatch(query, index)) {
        CFArrayRemoveValueAtIndex(storedItems(), index);
        status = errSecSuccess;
    }
    pthread_mutex_unlock(&lock);
    return status;
}

void HometeKeychainShimReset(void) {
    pthread_mutex_lock(&lock);
    CFArrayRemoveAllValues(storedItems());
    pthread_mutex_unlock(&lock);
}

// MARK: - dyldのinterpose

// 起動時に読み込まれた動的ライブラリの`__DATA,__interpose`にある組を、dyldがプロセス全体の呼び出しに当てはめる。
// このライブラリの中からの呼び出し（汎用パスワード以外を本物へ渡すとき）は差し替えられない
#define HOMETE_INTERPOSE(replacement, original)                                                    \
    __attribute__((used)) static const struct {                                                   \
        const void *replacement;                                                                  \
        const void *original;                                                                     \
    } interpose_##original __attribute__((section("__DATA,__interpose"))) = {                     \
        (const void *)(replacement), (const void *)(original)                                     \
    };

HOMETE_INTERPOSE(HometeKeychainShimAdd, SecItemAdd)
HOMETE_INTERPOSE(HometeKeychainShimCopyMatching, SecItemCopyMatching)
HOMETE_INTERPOSE(HometeKeychainShimUpdate, SecItemUpdate)
HOMETE_INTERPOSE(HometeKeychainShimDelete, SecItemDelete)
