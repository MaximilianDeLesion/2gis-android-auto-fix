# 2GIS Android Auto Fix

Простой скрипт без **root**, который возвращает отображение **2ГИС** в **Android Auto**, если приложение установлено из Galaxy Store, RuStore, AppGallery или через APK.

> **Важно (проверено на реальной машине, Android 17 / Android Auto 18.2):**
> - **Самый надёжный способ без костылей:** добавить второй (российский) аккаунт Google в Google Play и переустановить 2ГИС с него — после этого 2ГИС стабильно появляется и работает в Android Auto.
> - **Статус скрипта ниже (`adb install -r -i com.android.vending`):** экспериментальный / запасной вариант. В эмуляторе **Desktop Head Unit (DHU)** 2ГИС запускается нормально, но в **реальной машине** поведение нестабильное: при первом подключении он может запуститься без иконки в меню приложений, а при следующем подключении перестать запускаться (валидатор `CAR.VALIDATOR` в Android Auto 18.x проверяет не только `installerPackageName`, но и внутренний сервис `isPackageInstalledByPlayCheck`).

## В чём проблема?

2ГИС может быть недоступен в Google Play для части аккаунтов/регионов (изначально удалялся из Google Play в мае 2023 года). При установке из сторонних магазинов Android записывает в метаданные пакета установщик вроде `com.sec.android.app.samsungapps` (Galaxy Store) или `ru.vk.store` (RuStore).

Android Auto проверяет поле `installerPackageName` и скрывает навигационные приложения, установленные не из Google Play (`com.android.vending`). Из-за этого:
- переустановка 2ГИС, очистка кэша/данных и перезагрузка не помогают;
- включение «Неизвестные источники» в режиме разработчика Android Auto на новых версиях Android / AA помогает не всегда.

## Как это исправляет скрипт?

Скрипт **не скачивает сторонние APK** и **не требует root**:
1. Вытягивает с вашего же телефона уже установленный APK 2ГИС (поддерживаются и одиночный `base.apk`, и split APK).
2. Переустанавливает его поверх с сохранением всех данных, избранного и загруженных карт (`-r`), указывая установщиком Google Play (`-i com.android.vending`).
3. Проверяет, что `installerPackageName` изменился на `com.android.vending`.
4. Удаляет временные файлы с компьютера.

---

## Инструкция

### 1. Подготовка телефона
1. Включите **Режим разработчика** (Настройки → О телефоне → 7 раз нажмите на «Номер сборки»).
2. Включите **Отладка по USB** в настройках разработчика.
3. Подключите телефон к компьютеру по USB и подтвердите запрос **«Разрешить отладку по USB»**.

### 2. Подготовка ПК (ADB)
Убедитесь, что установлен `adb` (Android SDK Platform-Tools):
- Скачать с официального сайта: https://developer.android.com/tools/releases/platform-tools
- Распаковать и добавить папку в `PATH` (либо положить файлы скрипта прямо рядом с `adb.exe`).

### 3. Запуск

**Windows (простой способ):**
Скачайте репозиторий (Code → Download ZIP), распакуйте и запустите двойным кликом **`fix-2gis.bat`**.

**Windows (PowerShell):**
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\fix-2gis.ps1
```

**macOS / Linux:**
```bash
chmod +x fix-2gis.sh
./fix-2gis.sh
```

### 4. Проверка (важный нюанс!)
На новых версиях Android Auto (например, 18.x / Android 17) **в настройках на телефоне без подключённой машины** список приложений может не обновляться, и валидатор Android Auto пишет:
```text
W CAR.VALIDATOR: isPackageInstalledByPlayCheck service not connected
```
Поэтому проверять нужно **при реальном подключении к машине** (или через **Android Auto Desktop Head Unit (DHU)** на ПК).

---

## Ручной способ (без скрипта)

Если не хотите запускать скрипт, вот те же команды вручную:

```bash
# 1. Узнать путь к APK установленного 2ГИС
adb shell pm path ru.dublgis.dgismobile

# 2. Вытянуть APK на ПК (замените путь на вывод из шага 1)
adb pull /data/app/.../base.apk 2gis.apk

# 3. Переустановить поверх с сохранением данных и меткой Google Play
adb install -r -i com.android.vending 2gis.apk

# 4. Проверить результат
adb shell dumpsys package ru.dublgis.dgismobile | grep installerPackageName
```
Ожидаемый вывод:
```text
installerPackageName=com.android.vending
```

---

## Важно: как не потерять 2ГИС после следующего обновления

1. **Отключите автообновление 2ГИС** в **Galaxy Store**, **RuStore** и других магазинах — иначе при обновлении они снова перезапишут `installerPackageName` на себя, и 2ГИС опять исчезнет из Android Auto.
2. Когда захотите обновить 2ГИС позже, скачайте новый APK и установите его командой:
   ```bash
   adb install -r -i com.android.vending path/to/new-2gis.apk
   ```
   (данные и карты сохранятся).

---

## English summary

> **Update (tested on a real car, Android 17 / Android Auto 18.2):**
> - **Most reliable solution:** install 2GIS from Google Play using a Russian Google account (adding a secondary account works without changing your main account).
> - **ADB script status:** experimental fallback. While `adb install -r -i com.android.vending` works in Desktop Head Unit (DHU), real-car behavior on Android Auto 18.x is inconsistent (the app may auto-launch once without appearing in the app list, then stop launching on the next connection), because `CAR.VALIDATOR` also performs an `isPackageInstalledByPlayCheck` verification.

When 2GIS is installed from Galaxy Store, RuStore, or other third-party stores, Android Auto may hide it because `installerPackageName` is not `com.android.vending`.

These scripts (`fix-2gis.bat` / `fix-2gis.ps1` / `fix-2gis.sh`) pull the **already installed** 2GIS APK from your phone via `adb` and reinstall it in place with `-r -i com.android.vending`, preserving all user data and offline maps. No root required, no third-party APKs downloaded.

> **Note:** On recent Android Auto versions, verify in your actual car (or via Desktop Head Unit), as the launcher settings screen without a connected head unit may report `isPackageInstalledByPlayCheck service not connected`.

## License

MIT
