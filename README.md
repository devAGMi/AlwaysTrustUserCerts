# Always Trust User Certs

This module makes all installed user certificates part of the system certificate store, so that they will automatically be used when building the trust chain. This module makes it unnecessary to add the network_security_config property to an application's manifest.

Features:

* Support for multiple users
* Support for Magisk/KernelSU/KernelSU Next
* Support for devices with and without mainline/conscrypt updates

Depending on your Android version and Google Play Security Update version, your certificates will be either stored in `/system/etc/security/cacerts` or in `/apex/com.android.conscrypt/cacerts/`. This module handles all scenarios and works on any device from Android 7 until Android 16.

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

## Experimental Android 17 branch

This is an untested compatibility change, not a confirmed Android 17 release. On API 34+ the module defers collection until late boot, builds a separate snapshot of the stock CA store, skips empty/deleted files, and does not write to the Android user CA store. Only user 0 is collected by default; work-profile CAs are not promoted globally.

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

Shell scripts must use LF line endings. The repository enforces LF with `.gitattributes`. Do not package a previously checked-out CRLF copy with Explorer or another archiver. Package committed files with `git archive --format=zip --output=../AlwaysTrustUserCerts-v1.4-test2.zip HEAD` from the repository directory. If an older installation reports shell syntax errors, reinstall the LF package and reboot.

### KeyChain visibility (test3)

The service checks the platform KeyChain process even if it starts after the first Zygote scan, and logs whether the generated CA directory is visible there. A successful mount is not proof of TLS trust or visibility in other applications. The external CA scanner now logs missing approval files. This change has not been tested on a device.
