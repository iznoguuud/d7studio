# AndroidDemo

An Android program made with D7 Studio: one phone-sized form that shows every control of D7 Studio's Android runtime,
designed in D7 Studio's form designer with Delphi 7's components and compiled by D7 Studio's own Android compiler -
no RAD Studio, Free Pascal or Android SDK. On the device each control lies where the designer draws it, in Material 3's
look and the phone's own colours.

## Build and run

- It needs D7 Studio with its Android support. To run it from D7 Studio, Android's platform tools (`adb`) and a device:
  a phone with USB debugging on, or an emulator.
- D7 Studio's Setup installs it into Delphi 7's `Demos\AndroidDemo`.
- Open `AndroidDemo.dpr` in D7 Studio and choose *Run ▸ Run* (F9): D7 Studio builds `AndroidDemo.apk`, installs it on the
  device and starts it under the debugger - set a breakpoint in `DemoMain.pas` first to stop in it. *Run ▸ Run Without
  Debugging* (Shift+Ctrl+F9) just starts it.
- Or `.\build.ps1 -Run`: D7 Studio's command-line build, `d7build.exe`, makes the package, then `adb` installs and starts
  it.
- `AndroidDemo.dof` makes it an Android program (*Project ▸ Options ▸ Application ▸ Target platform*) and names its
  package, `org.d7studio.androiddemo` (*Project ▸ Options ▸ Android*).

## What to try

- **Buttons.** *Say hello* shows a message with the name typed under *Text*. *Count* counts its taps in its caption. The
  third button is locked until *Unlock the third button* is ticked.
- **Text.** The name field and the notes take the phone's keyboard.
- **Choices.** *Show the notes* hides and shows the notes; the radio buttons make their text small, normal or large.
  *Always on* is a disabled check box, drawn faint as Material draws it.
- **Lists.** Tap a colour or choose a fruit: the label beside them says which. The combo box's items open in Android's
  menu; the one under it is disabled.
- **Clock.** The time above comes from a timer; the radio group makes it tick every second or every five seconds.
- **Tap me.** The panel counts the taps on it.
- **Menus.** The menu of the title bar has *About* and *Reset*; a long press on the title opens its popup menu.
- What happened last is in the panel at the foot of the screen.
