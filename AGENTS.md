# Visual Forge repository instructions

## Versioning

- Every completed change set must receive a new app version before it is packaged, committed, or pushed.
- Update both `CFBundleShortVersionString` and `CFBundleVersion` in `Packaging/Info.plist`.
- Use a semantic patch increment for fixes and small improvements, a minor increment for new features, and a major increment for breaking changes unless the user requests a specific version.
- Increment the numeric build number for every version change.
- Report the resulting version and build number when handing off the change.
