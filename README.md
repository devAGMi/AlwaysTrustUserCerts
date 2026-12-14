# Always Trust User Certs

This module copies selected CA certificates into a generated system certificate store on a rooted test device. A certificate appearing in that store does not guarantee TLS acceptance: application-specific trust policies, Certificate Transparency (CT), and mount isolation still apply. For applications you develop, Android's Network Security Configuration is the recommended approach.

Features:

* The original module supported multiple users; this branch intentionally collects only user 0.
* Support for Magisk/KernelSU/KernelSU Next
* Support for devices with and without mainline/conscrypt updates

Depending on your Android version and Google Play Security Update version, your certificates will be either stored in `/system/etc/security/cacerts` or in `/apex/com.android.conscrypt/cacerts/`. The upstream version supported Android 7 through 16. This branch has been tested on one Android 17 (SDK 37) device with Magisk; regression testing on older releases and other root managers remains outstanding.

More background information can be found [in this blogpost](https://blog.nviso.eu/2025/06/05/intercepting-traffic-on-android-with-mainline-and-conscrypt/).
## Usage

### Installing certificates

Install the certificate as a user certificate and restart the device.

### Removing certificates

Remove the certificate from the user store through the settings and restart the device.

## Changelog

### v1.3

* Fixed bug on A14+

### v1.2

* Added automatic update support

### v1.1

* Fixed permission issue for non-conscrypt
* Fixed removal of certs for non-conscrypt
* Renamed repo

### v1.0

* Add support for mainline/conscrypt certificates
* Add support for multiple users
* Add support for KernelSU

### v0.4.1

* Supports Android 10
* Updated Module to be compatible with latest Magisk module template (v20.4+)

### v0.3

* The module now removes all user-installed certificates from the system store before copying them over, so that user certificates that were removed will no longer be kept in the system store.

### v0.2

* Fixed directory creation bug
* Updated Module to be compatible with latest Magisk module template (v15+)

### v0.1

* Initial release

## Android 17 compatibility (v1.4-test3)

The module's certificate collection and mount behavior have been verified on the reported Android 17 device. This is not a universal compatibility guarantee. On API 34+ the module defers collection until late boot, builds a separate snapshot of the stock CA store, skips empty/deleted files, and does not write to the Android user CA store. Only user 0 is collected by default; work-profile CAs are not promoted globally.

Remove a user CA using Settings and reboot. The generated snapshot is rebuilt at boot. Android/individual applications may cache trust decisions, so live revocation is not promised. If Settings itself fails to delete the user entry, disable the module, reboot, remove it using Settings, and report the failure. No user CA files are deleted by this module.

### Optional cert-add folder (API 34+)

Create cert-add in internal storage. Files must be single PEM or DER CA certificates named using the OpenSSL subject_hash_old convention, e.g. 2619442d.0. The module ignores arbitrary filenames and never trusts shared-storage files without an exact fingerprint approved by root.

On a trusted computer verify the CA and obtain its filename and SHA-256 (of the exact file to copy):

    openssl x509 -in my-ca.pem -noout -subject -fingerprint -sha256 -subject_hash_old
    sha256sum my-ca.pem

For DER, add -inform DER to openssl. Rename the exact file to HASH.0 and copy it into cert-add. Create /data/adb/modules/trustusercerts/approved.sha256 as root, mode 600, with one line per approved file: lowercase SHA-256, two spaces, then filename. Reboot after approving. Removing a file or its approval and rebooting removes its generated copy. Files from this folder are system-only and are not installed into the user CA store. Do not use a shared-storage CA you have not independently verified.

Without an available OpenSSL executable, the on-device script checks PEM framing, base64 decoding, and DER framing only, not full X.509 semantics. The fingerprint approval is therefore essential. Test only on a device you control. Disable the module and reboot to restore stock mounts.

Logs: /data/adb/modules/trustusercerts/log.txt. Android 17 ROMs and root managers differ in their mount namespaces and SELinux policies; check the log before assuming success.

### Windows packaging

Shell scripts must use LF line endings. The repository enforces LF with `.gitattributes`. Do not package a previously checked-out CRLF copy with Explorer or another archiver. Package committed files with `git archive --format=zip --output=../AlwaysTrustUserCerts-v1.4-test3.zip HEAD` from the repository directory. If an older installation reports shell syntax errors, reinstall the LF package and reboot.

### KeyChain visibility (test3)

The service checks the platform KeyChain process even if it starts after the first Zygote scan, and logs whether the generated CA directory is visible there. A successful mount is not proof of TLS trust or visibility in other applications. The external CA scanner now logs missing approval files. The reporter confirmed that the certificate is displayed in Android Settings after this change.

### Validation report — 2026-12-14

Device: Android 17 (SDK 37), Magisk, module v1.4-test3. Results are based on the device owner's logs and subsequent confirmation of the external CA tests.

| Check | Result |
|---|---|
| Stock CA snapshot | 142 original CAs retained |
| Added CA | 143 system aliases; matching X.509 SHA-256 fingerprint |
| DER-to-PEM conversion | Same certificate fingerprint before and after conversion |
| KeyChain / Settings | Added CA visible |
| External PEM / DER import | Reported working with explicit approval |
| External CA without approval | Skipped, as shown in logs |
| Approval removed, then reboot | Reporter confirmed removal from generated store |
| External file removed, then reboot | Reporter confirmed removal from generated store |
| Dedicated empty/invalid-file test | Not separately reported |
| Android 16 and other root managers | Regression tests pending for this branch |

### Certificate Transparency and mount isolation

The independent [TLS Diagnostic](https://github.com/devAGMi/tls-checker) application reproduced different TLS outcomes on this device. With the same laboratory CA and test hostname, target SDK 36 reported CT not required and HTTP 200; target SDK 37 with default configuration reported CT required and rejected the TLS handshake; the target SDK 37 debug-only control reported CT not required and HTTP 200. The failing exception was `Trust anchor for certification path not found`, despite the CA being present in AndroidCAStore and acceptedIssuers. This strongly supports CT as the explanation in this controlled comparison; it is not proof of every third-party application's failure.

The module does not disable CT, modify application TLS policy, or override application-specific mount isolation. Processes excluded from module mounts may not see the generated CA store. Root access is not required by the diagnostic application. Use controlled test endpoints and Android's official [Network Security Configuration](https://developer.android.com/privacy-and-security/security-config) for applications you develop.

The branch remains experimental until regression testing is complete. No automatic update or stable release has been published from this branch.
