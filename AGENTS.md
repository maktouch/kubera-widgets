# Agent Instructions

After completing any task change, increment the build number, build the `KuberaWidgets` Xcode scheme, and replace the locally installed app bundle so the embedded widget extension is updated too.

Increment `CURRENT_PROJECT_VERSION` in `KuberaWidgets.xcodeproj/project.pbxproj` once per completed task.

Use:

```sh
xcodebuild -scheme KuberaWidgets -project KuberaWidgets.xcodeproj -destination 'platform=macOS,arch=arm64' build
```

Then install the built `KuberaWidgets.app` over the locally installed copy and reload widgets.
