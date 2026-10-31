# Global agent instructions

## Android

- Never use `adb shell monkey`, not even to launch an app: its random event can be a rotation,
  which turns the phone's auto-rotate back on. Launch with
  `adb shell am start -n <pkg>/<activity>` (find the activity with
  `adb shell cmd package resolve-activity --brief <pkg>`).
