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

CF_ASSUME_NONNULL_END

#endif
