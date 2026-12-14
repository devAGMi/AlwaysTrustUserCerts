## v1.4-test3 (experimental; validation update 2026-12-14)

* Deferred modern Android CA collection to late boot and separated the generated store from the user store.
* Skip empty inputs, normalize PEM/DER certificates and handle hash-name collisions.
* Added explicitly approved external CA imports from cert-add (API 34+).
* Enforced LF script line endings and added early logging.
* Added KeyChain visibility checks and diagnostics for missing external approvals.
* Reporter verified Android 17 collection, visibility in Settings, external PEM/DER import and removal after reboot.
* Documented Certificate Transparency limitations, observed mount isolation, and remaining regression tests.
* No change to CT or application-specific trust policies.

## v1.3

* Fixed bug on A14
* Fixed bug on A15/A16

## v1.2

* Added automatic update support

## v1.1

* Fixed permission issue for non-conscrypt
* Fixed removal of certs for non-conscrypt
* Renamed repo

## v1.0

* Add support for mainline/conscrypt certificates
* Add support for multiple users
* Add support for KernelSU

## v0.4.1

* Supports Android 10
* Updated Module to be compatible with latest Magisk module template (v20.4+)

## v0.3

* The module now removes all user-installed certificates from the system store before copying them over, so that user certificates that were removed will no longer be kept in the system store.

## v0.2

* Fixed directory creation bug
* Updated Module to be compatible with latest Magisk module template (v15+)

## v0.1

* Initial release
