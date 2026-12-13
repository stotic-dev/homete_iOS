//
//  HometeKeychainShim.h
//  KeychainShim
//
//  Keychainの汎用パスワードの項目を、プロセスの中のメモリに置き換える（doc/adr/0081）。
//  このライブラリが起動時に読み込まれると、SecItemAdd・SecItemCopyMatching・SecItemUpdate・SecItemDeleteの呼び出しが
//  下の関数に来る。汎用パスワード以外の項目は本物のAPIへ渡す。
//

#ifndef HOMETE_KEYCHAIN_SHIM_H
#define HOMETE_KEYCHAIN_SHIM_H

#include <CoreFoundation/CoreFoundation.h>
#include <Security/Security.h>
#include <stdbool.h>

CF_ASSUME_NONNULL_BEGIN

/// 差し替えが効いているかを確かめるためのservice。
/// このserviceの汎用パスワードを`SecItemCopyMatching`で引くと、差し替えが効いていれば`errSecSuccess`を返す。
/// 効いていなければ本物のKeychainを引き、項目が無いので`errSecItemNotFound`になる
#define HOMETE_KEYCHAIN_SHIM_PROBE_SERVICE "homete.keychain-shim.probe"

/// 差し替え後の`SecItemAdd`
OSStatus HometeKeychainShimAdd(CFDictionaryRef attributes, CFTypeRef _Nullable * _Nullable CF_RETURNS_RETAINED result);
/// 差し替え後の`SecItemCopyMatching`
OSStatus HometeKeychainShimCopyMatching(CFDictionaryRef query, CFTypeRef _Nullable * _Nullable CF_RETURNS_RETAINED result);
/// 差し替え後の`SecItemUpdate`
OSStatus HometeKeychainShimUpdate(CFDictionaryRef query, CFDictionaryRef attributesToUpdate);
/// 差し替え後の`SecItemDelete`
OSStatus HometeKeychainShimDelete(CFDictionaryRef query);
/// メモリに持っている項目をすべて消す（テストで使う）
void HometeKeychainShimReset(void);

/// このプロセスで、SecItem*がメモリ上の保存に差し替わっているか
///
/// interposeは呼び出し側のバイナリのSecItem*の参照に効くので、このライブラリの中ではなく呼び出し側で
/// `SecItemCopyMatching`を呼ぶようにinlineにしている。差し替わっていなければ本物のKeychainを引くが、
/// 確かめ用のserviceの項目は無いので何も読まず、許可のダイアログも出ない
static inline bool HometeKeychainShimIsInterposed(void) {
    const void *keys[] = { kSecClass, kSecAttrService };
    const void *values[] = { kSecClassGenericPassword, CFSTR(HOMETE_KEYCHAIN_SHIM_PROBE_SERVICE) };
    CFDictionaryRef query = CFDictionaryCreate(
        kCFAllocatorDefault, keys, values, 2, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks
    );
    OSStatus status = SecItemCopyMatching(query, NULL);
    CFRelease(query);
    return status == errSecSuccess;
}

CF_ASSUME_NONNULL_END

#endif
