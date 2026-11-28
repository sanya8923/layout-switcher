# LayoutSwitcher

A tiny open-source replacement for Punto Switcher on macOS. Tap **Option** once, and the last word you typed is
retyped in the other keyboard layout (Russian ↔ English). The layout switches too. That is the whole program.

[Русская версия ниже](#по-русски)

- **No network.** The binary contains no networking code at all.
- **Nothing is written to disk.** There are no logs and no history. The last word lives only in memory, up to 64 characters.
- **No dependencies.** It is plain Swift and macOS system frameworks. Build it from source in a minute.

## What it does

- **Tap Option** (left or right; press and release with no other key in between). `ghbdtn` becomes `привет` and
  `Ghbdtn` becomes `Привет`. A trailing space is kept.
- **Tap again** to undo: the word and the layout go back.
- **Select text and tap Option** to convert the whole selection. The direction is chosen by its letters: mostly
  Cyrillic goes to Latin, and the other way round. Multi-line selections are pasted through the clipboard, and your
  clipboard is restored 0.6 s later.
- **Nothing typed, nothing selected:** Option just switches the layout.
- **Option combinations are left alone:** Option+letter, Option+arrow, Option+click work as usual. Holding Option
  longer than 0.8 s is not a tap.

The remembered word is cleared by a mouse click, switching apps, arrows, Home/End, Return, Tab, Esc, or any
Cmd/Ctrl/Option shortcut. Backspace removes characters from it as well.

Safety:
- **Password fields** (macOS secure input) are never seen or touched.
- **Before deleting anything,** LayoutSwitcher reads the text before the cursor through Accessibility. If it differs
  from what it remembers (autocorrect, paste), it does nothing. Terminals skip this check, because their prompt
  cursor is not visible to Accessibility.
- **Holding a letter** makes macOS show the accent popup, so key repeats never reach the screen. After that the
  word is forgotten until the next space.
- **Selections in terminals** are not converted, because terminal output cannot be replaced by typing.

## Layouts

The character table is read from the macOS layouts themselves (`UCKeyTranslate`), not hard-coded. It works with
**ABC** or **U.S.** plus any Cyrillic layout (**Russian**, **Russian – PC**, Ukrainian, Belarusian). With the Mac
**Russian** layout, comma is Shift+6 and period is Shift+7. So `,` on the Latin side becomes `б`, and `^` becomes `,`.

Tested on macOS 14 (Apple Silicon) with ABC and Russian. Checked by hand in agterm, Google Chrome and Telegram
Desktop.

## Build and install

You need the Xcode Command Line Tools (Swift 6): `xcode-select --install`.

```
swift test                      # 48 tests: RU↔EN conversion and word/Option logic
./scripts/make-signing-cert.sh  # optional, once: local self-signed code-signing certificate
./scripts/build.sh              # → build/LayoutSwitcher.app
./scripts/install.sh            # → ~/Applications, start at login (LaunchAgent), launches the app
```

Why a local certificate: macOS ties the Input Monitoring and Accessibility permissions to the code signature. With
a stable certificate, permissions survive rebuilds. With ad-hoc signing (`-`) you have to grant them again after
every build. The certificate lives in its own keychain file, `signing/` (ignored by git). Your login keychain is
not touched.

Debug: `LAYOUTSWITCHER_DEBUG=1 build/LayoutSwitcher.app/Contents/MacOS/LayoutSwitcher` prints decisions to the
terminal, including the converted words. Normal runs print nothing.

## Permissions

On first launch macOS shows two prompts. If you dismissed them, enable the app by hand:

1. System Settings → Privacy & Security → **Input Monitoring** → turn on **LayoutSwitcher**.
2. System Settings → Privacy & Security → **Accessibility** → turn on **LayoutSwitcher**.

If the app is not in a list, click **+** and choose `~/Applications/LayoutSwitcher.app`. A grey keyboard icon in
the menu bar means something is missing; the menu says what. No restart is needed: the app rechecks every 2 seconds.

## Turning it off

- Pause: menu bar icon → **Пауза** (Pause).
- Quit: menu bar icon → **Выйти** (Quit). After a quit from the menu it stays off until the next login.
- Uninstall: `./scripts/uninstall.sh`. It removes the login item and moves the app to the Trash. Then remove
  LayoutSwitcher from Input Monitoring and Accessibility with **−**.

## Removing Punto Switcher

Both programs react to Option, so with both running a word gets converted twice. Quit Punto first.

1. Quit: Punto menu bar icon → Quit. Remove it from System Settings → General → Login Items.
2. Remove completely: `./scripts/remove-punto.sh` (asks for the admin password). It first unloads
   `ru.yandex.desktop.PuntoSwitcher.UninstallReporter`, a background agent that watches the Punto app folder. Then
   it moves the app, its settings and its cache to the Trash.
3. Remove Punto Switcher from Input Monitoring and Accessibility with **−**.

## Code

- `Sources/SwitcherCore` — pure logic, no system calls: the word buffer, Option-tap detection, RU↔EN conversion.
- `Sources/SwitcherKit` — macOS: listen-only event tap, layouts (TIS), Accessibility, synthetic typing.
- `Sources/LayoutSwitcher` — the menu bar app.
- `scripts/e2e/drive.swift` — types real-looking key events and taps Option, for manual end-to-end checks.

The event tap is listen-only. LayoutSwitcher never delays, blocks or changes your keystrokes, even if it hangs.

License: MIT.

---

## По-русски

Маленькая замена Punto Switcher для macOS с открытым кодом. Одиночное нажатие **Option** переводит последнее
набранное слово в другую раскладку (русская ↔ английская) и переключает раскладку. Больше ничего.

- **Сети нет:** в программе нет ни одного сетевого вызова.
- **На диск ничего не пишется:** логов и истории нет. Последнее слово хранится только в памяти, до 64 символов.
- **Зависимостей нет:** Swift и системные библиотеки macOS. Собирается из исходников за минуту.

**Что делает.**
- Нажать и отпустить Option (левый или правый, других клавиш между) — `ghbdtn` → `привет`. Пробел после слова
  остаётся.
- Второе нажатие подряд — откат.
- Выделенный текст по Option переводится целиком.
- Если слова и выделения нет, Option только переключает раскладку.
- Option в сочетаниях (Option+буква, Option+стрелка, Option+клик) работает как обычно.

Слово забывается после клика мышью, смены программы, стрелок, Return, Tab, Esc и сочетаний с Cmd, Ctrl, Option.
Backspace стирает символ и из памяти программы.

**Защита от порчи текста.**
- В полях пароля программа ничего не делает.
- Перед стиранием она сверяет текст перед курсором через Универсальный доступ. Если там не то, что она помнит,
  ничего не трогает.
- Выделение в терминале не переводится.

**Раскладки.** Таблицу символов программа берёт из самих раскладок macOS. Подходят ABC или U.S. и любая
кириллическая: «Русская», «Русская – ПК», украинская, белорусская. Проверено на macOS 14 (Apple Silicon) с ABC и
маковской «Русской» — руками в agterm, Google Chrome и Telegram Desktop.

**Сборка и установка.** Нужны Command Line Tools: `xcode-select --install`. Затем:

```
swift test
./scripts/make-signing-cert.sh   # по желанию, один раз: разрешения не слетают после пересборки
./scripts/build.sh
./scripts/install.sh             # ~/Applications и автозапуск при входе
```

**Разрешения.** Системные настройки → Конфиденциальность и безопасность → **Мониторинг ввода** и
**Универсальный доступ** → включить **LayoutSwitcher**. Серый значок клавиатуры в строке меню — чего-то не
хватает, в меню написано, чего именно.

**Выключить.** Пауза и выход — в меню значка. Удалить — `./scripts/uninstall.sh`, затем снять программу в обоих
разрешениях кнопкой «−».

**Удалить Punto Switcher.**
1. Выйти из Punto и убрать его из Основные → Объекты входа.
2. Запустить `./scripts/remove-punto.sh` (спросит пароль администратора). Скрипт сначала выгружает
   `UninstallReporter` — фоновую программу Яндекса, которая следит за папкой Punto. Потом переносит в Корзину
   программу, её настройки и кэш.
3. Снять Punto в «Мониторинге ввода» и «Универсальном доступе».

Лицензия — MIT.
