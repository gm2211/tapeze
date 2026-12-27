# release Specification

## Purpose

Archiving, exporting and uploading Tapeze builds to TestFlight.

## Requirements

### Requirement: Refuse to ship without the app group entitlement

The TestFlight upload SHALL refuse an IPA in which the app or the keyboard extension is signed without the app group entitlement, or which contains no app bundle, because such a build silently gives each side a private settings store (build 47). Release scripts SHALL NOT turn code signing off (ast-grep rule release-keeps-code-signing).

- Implementation: scripts/upload-testflight.sh
- Implementation: scripts/app-group-check.sh
- Implementation: scripts/asc-auth.sh
- Implementation: scripts/testflight-status.sh
- Implementation: Config/TestFlightExportOptions.plist
- Implementation: Tapeze.xcodeproj/project.pbxproj
- Test-source: Tests/Release/test-app-group-check.sh
- Formal: none (inspects signed bundles with codesign; covered by a native test on ad-hoc signed IPAs)
- Verify: test an IPA whose app and keyboard carry the app group ships
- Verify: test an IPA whose keyboard lacks the app group is refused
- Verify: test an IPA whose app lacks the app group is refused
- Verify: test an unsigned-entitlement IPA (build 47) is refused
- Verify: test an IPA with no app bundles is refused

#### Scenario: Keyboard signed without the group

- **WHEN** the exported IPA's keyboard extension lacks com.apple.security.application-groups for group.com.gm2211.tapeze
- **THEN** the upload stops before validation with "Refusing to ship"
