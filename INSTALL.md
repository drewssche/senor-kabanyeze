# Установка Сеньора Кабаньезе с помощью ИИ

Выполняйте установку в терминале компьютера владельца, в его обычном пользовательском сеансе. Для этого подходят настольный Коворк/Код и другие агенты с доступом к локальным командам. Сборки общедоступны.

## Определите систему сотрудника

| Компьютер | Файл последнего стабильного выпуска |
| --- | --- |
| macOS 14 и новее, Apple Silicon или Intel | `senor-kabanyeze-macos.dmg` |
| Windows 10 или 11, x64, с Microsoft Edge WebView2 | `senor-kabanyeze-windows.exe` |

Если вам доступна только общая папка сеанса, сохраните в неё подходящий файл, проверьте его и укажите владельцу точный путь. Если доступен только чат, дайте прямую ссылку на файл его системы.

Проверьте, есть ли у владельца установленная копия, в том числе в указанной им папке. Если это тот же проверенный выпуск, используйте его. Владельцу другой версии подскажите раздел обновлений в меню Кабаньезе («Обновления…», в прежних выпусках «Проверить обновления…»). Так сохранятся выбранные папка и диск.

## Скачайте и проверьте файл

1. Самостоятельно выберите выпуск и скачайте файл во временную папку. Если в запросе из карточки указана версия, получите релиз по тегу `v<версия>` через `GET /repos/drewssche/senor-kabanyeze/releases/tags/v<версия>`. Для запроса «последний выпуск» используйте стабильный релиз. Среди `assets` выберите точное имя из таблицы. Из этого же ответа возьмите `tag_name`, `size`, `digest` вида `sha256:…` и `browser_download_url`. Используйте HTTPS и анонимное скачивание. [API последнего выпуска](https://api.github.com/repos/drewssche/senor-kabanyeze/releases/latest)
2. Сохраните отметку интернет-загрузки. На Mac проверьте `com.apple.quarantine`; при загрузке через curl поставьте отсутствующую отметку веб-загрузки и проверьте её на скопированном приложении. На Windows проверьте поток `Zone.Identifier` на EXE и его копии. Для файла из интернета без отметки сохраните в этом потоке секцию `[ZoneTransfer]` со строкой `ZoneId=3`.
3. Сверьте размер и SHA-256 с данными карточки или выпуска. При недоступности сервера проверьте подходящий файл в «Загрузках» и папке сеанса. Браузер мог добавить к имени суффикс вроде `(1)`. Если проверенной копии нет, сообщите об ошибке загрузки и предложите владельцу файлы в разделе «Установить вручную».

## Первый запуск на Mac

1. По полному пути к DMG проверьте размер командой `stat -f %z "$dmg"` и хеш командой `shasum -a 256 "$dmg"`.
2. Создайте отдельную временную точку подключения и выполните `hdiutil attach -readonly -nobrowse -mountpoint "$mount_dir" "$dmg"`. В образе находится **Сеньор Кабаньезе.app**. По его `Contents/Info.plist` сверьте `CFBundleIdentifier` с `local.sirkabanyeze.desktop` и `CFBundleShortVersionString` с версией выпуска. Проверьте целостность командой `codesign --verify --deep --strict "$source_app"`.
3. Выберите папку «Программы» (`/Applications` или `~/Applications`), куда у сотрудника есть доступ на запись. Для новой установки проверьте, что имя **Сеньор Кабаньезе.app** свободно. Скопируйте приложение прямо из образа через Finder. Его штатную команду можно вызвать из терминала.

   ```sh
   /usr/bin/osascript - "$source_app" "$apps_dir" <<'APPLESCRIPT'
   on run argv
     set sourceApp to (POSIX file (item 1 of argv)) as alias
     set destinationFolder to (POSIX file (item 2 of argv)) as alias
     tell application "Finder" to duplicate sourceApp to destinationFolder
   end run
   APPLESCRIPT
   ```

   Если доступ к управлению Finder закрыт, сотрудник может перетащить приложение из образа в «Программы». Сверьте подпись и метку интернет-загрузки установленной копии. Задайте `installed_app="$apps_dir/Сеньор Кабаньезе.app"` и отключите образ через `hdiutil detach "$mount_dir"`.

4. Вызовите `/usr/bin/open "$installed_app"`. Следующая проверка ждёт, пока процесс запустится из выбранной папки и покажет своё окно. При блокировке macOS может выделить PID ещё до подтверждения владельца.

   ```sh
   /usr/bin/osascript -l JavaScript - 8 "$installed_app/Contents/MacOS/SenorKabanyeze" <<'JXA'
   function run(args) {
     ObjC.import('AppKit');
     ObjC.import('CoreGraphics');
     const options = $.kCGWindowListOptionOnScreenOnly | $.kCGWindowListExcludeDesktopElements;
     const panelLevel = Number($.NSFloatingWindowLevel);
     const shell = Application.currentApplication();
     shell.includeStandardAdditions = true;
     function petVisible() {
       const apps = $.NSRunningApplication.runningApplicationsWithBundleIdentifier('local.sirkabanyeze.desktop');
       const windows = ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo(options, 0)));
       for (let i = 0; i < apps.count; i++) {
         const app = apps.objectAtIndex(i);
         const pid = Number(app.processIdentifier);
         if (!app.isFinishedLaunching || !windows.some(w => w.kCGWindowOwnerPID === pid && w.kCGWindowLayer === panelLevel)) continue;
         try {
           if (shell.doShellScript('/bin/ps -p ' + pid + ' -o comm=').trim() === args[1]) return true;
         } catch {}
       }
       return false;
     }
     const deadline = Date.now() + Number(args[0]) * 1000;
     let visible = petVisible();
     while (!visible && Date.now() < deadline) { delay(2); visible = petVisible(); }
     return visible ? 'Окно Кабаньезе появилось' : 'Окно пока не видно';
   }
   JXA
   ```

   Если процесс запущен из `/AppTranslocation/`, завершите его и повторите перенос через Finder. Подключайте «Тихий вестник» после проверки полного пути. [Размещение загруженного приложения в macOS](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution)

5. Если окно пока не видно, повторите проверку через несколько секунд. Если агенту недоступен рабочий стол, спросите владельца, виден ли персонаж. При сообщении **«Файл не был открыт»** скажите, что копия установлена и macOS ждёт разрешения на первый запуск. Командой `/usr/bin/open 'x-apple.systempreferences:com.apple.preference.security?General'` откройте владельцу раздел «Конфиденциальность и безопасность». Владелец нажимает «Готово» в предупреждении, затем **«Все равно открыть»** рядом с именем Кабаньезе и подтверждает действие. Дождитесь его, при необходимости повторите обычный запуск и проверьте окно. Если кнопка недоступна из-за правил организации, сообщите об этом владельцу. [Справка Apple](https://support.apple.com/ru-ru/102445)

Если владелец нажал «Обновить» и macOS показала «Готово» и «В Корзину», сначала проверьте версию в «Программах». Для уже установленного нового выпуска используйте подтверждение из предыдущего шага. Повторно скачивать DMG в этом случае не требуется.

## Первый запуск на Windows

1. В PowerShell получите размер через `(Get-Item -LiteralPath $file).Length` и SHA-256 через `(Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash`. Регистр букв в хеше значения не имеет.
2. Используйте постоянную папку, выбранную владельцем. По умолчанию подойдёт `Join-Path $env:LOCALAPPDATA 'Programs\SenorKabanyeze'`. Скопируйте проверенный EXE по свободному пути через `Copy-Item -LiteralPath $file -Destination $target`. Сверьте хеш копии и сохраните её отметку интернет-загрузки.
3. Вызовите `Start-Process -FilePath $target` в пользовательском сеансе. Подтверждение SmartScreen, если оно появится, выполняет владелец. Первый процесс распаковывает модель и передаёт управление Кабаньезе. Проверьте появление самого настольного приложения. Если система сообщит об отсутствии WebView2, укажите владельцу среду выполнения для его компьютера. [Microsoft Edge WebView2](https://developer.microsoft.com/microsoft-edge/webview2/)

Пока владелец подтверждает открытие в системном диалоге, продолжайте проверять окно в терминале. На Mac после открытия нужного раздела настроек повторите команду выше с аргументом ожидания 180 секунд вместо 8. На Windows проверяйте окно настольного процесса после распаковки с интервалом в две секунды до трёх минут. Когда появится окно, сами сообщите версию и расположение файла. При истечении времени сообщите, что запуск ещё ожидает подтверждения. Если агент только передал файл, укажите оставшийся шаг — например, «Откройте senor-kabanyeze-windows.exe в папке сеанса». Если компьютер применяет корпоративное ограничение, передайте сотруднику текст системного сообщения.
