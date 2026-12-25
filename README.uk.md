<p align="center">
  <img src="docs/assets/banner.png" width="860" alt="VoidBar: Claude Code і Codex у вирізі MacBook. Око з чорних кубиків із білим кубом замість зіниці, на червоному">
</p>

<h1 align="center">VoidBar</h1>

<p align="center">
  <strong>Dynamic Island для нотча вашого Mac — з живим моніторингом агентів Claude Code і Codex.</strong><br>
  Безкоштовний нативний застосунок для macOS з відкритим кодом. Клацнули на нотч — відкрився, відвели курсор — зник.
</p>

<p align="center">
  <a href="https://github.com/xand0dev/VoidBar/releases/latest"><img alt="Завантажити для macOS" src="https://img.shields.io/badge/Завантажити_для_macOS-C60D17?style=for-the-badge&logo=apple&logoColor=white"></a>
  <a href="https://xand0dev.github.io/VoidBar/"><img alt="Сайт" src="https://img.shields.io/badge/Сайт-0E0204?style=for-the-badge&logo=safari&logoColor=white"></a>
</p>

<p align="center">
  <a href="https://github.com/xand0dev/VoidBar/releases/latest"><img alt="Останній реліз" src="https://img.shields.io/github/v/release/xand0dev/VoidBar?color=0E0204&label=release"></a>
  <a href="https://github.com/xand0dev/VoidBar/actions/workflows/build.yml"><img alt="Збірка" src="https://github.com/xand0dev/VoidBar/actions/workflows/build.yml/badge.svg"></a>
  <a href="https://github.com/xand0dev/VoidBar/stargazers"><img alt="Зірки на GitHub" src="https://img.shields.io/github/stars/xand0dev/VoidBar?color=C60D17&logo=github"></a>
  <a href="LICENSE"><img alt="Ліцензія MIT" src="https://img.shields.io/github/license/xand0dev/VoidBar?color=0E0204"></a>
  <img alt="macOS 15+" src="https://img.shields.io/badge/macOS-15%2B-000?logo=apple">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white">
</p>

<p align="center">
  <a href="#моніторинг-агентів">Агенти</a> ·
  <a href="#що-всередині">Можливості</a> ·
  <a href="#встановлення">Встановлення</a> ·
  <a href="#збірка-з-коду">Збірка</a> ·
  <a href="#як-долучитися">Долучитися</a> ·
  <a href="README.md">English</a>
</p>

<p align="center">
  <img src="docs/assets/panel-tour.gif" width="860" alt="VoidBar: «Огляд» із годинником із кубиків, вкладка агентів із чотирма сесіями Claude Code і Codex, одна сесія детально, переклад та історія буфера">
</p>

**VoidBar** перетворює порожнечу навколо нотча MacBook на панель, що відкривається кліком (або наведенням, якщо так зручніше): «Огляд» із годинником із кубиків, музика й мікшер звуку для кожного застосунку, полиця файлів, історія буфера, фокус-таймер, нотатки, переклад, календар і погода — а також **живий перегляд кожної сесії Claude Code і Codex**, який піднімає руку, коли агент чекає на вас.

Жодного Electron, акаунтів, аналітики чи сервера VoidBar. Лише SwiftUI, AppKit і macOS.

> [!TIP]
> Якщо VoidBar знайшов місце на вашому Mac — **[поставте зірочку](https://github.com/xand0dev/VoidBar/stargazers)**: саме так його знаходять інші.

## Навіщо

- **Нотч стає Dynamic Island.** Музика, таймери й агенти — живою активністю навколо нотча; клацніть, щоб відкрити панель.
- **Для тих, хто працює з AI-агентами.** Видно, яка сесія Claude Code чи Codex працює, думає, завершила або чекає на вашу відповідь — без перемикання між терміналами.
- **Тихо, поки все гаразд.** AMOLED-чорний і графіт; панель привертає увагу, лише коли агент чекає або ліміт закінчується.
- **Нативно й приватно.** Swift 6, SwiftUI, AppKit, без сторонніх залежностей. Кожен мережевий запит описано в [PRIVACY.md](PRIVACY.md).

## Моніторинг агентів

<p align="center">
  <img src="docs/assets/agents.jpg" width="860" alt="Вкладка агентів: чотири сесії Claude Code і Codex — працює, чекає на вас, думає, готово">
</p>

Кожна сесія Claude Code (у терміналі чи в застосунку) і Codex отримує фігурку з назвою проєкту, поточним кроком і часом роботи:

| Стан | Що означає |
| --- | --- |
| **Працює** | Виконує інструмент, напр. `Edit · AgentFigure.swift` |
| **Чекає на вас** ✋ | Запит дозволу чи питання. Фігурка піднімає руку у вкладці, її блок червоніє на «Огляді», і руку видно в закритому нотчі |
| **Думає** | Обробляє ваш запит |
| **Готово** | Завершила, і коли саме |

Відкрийте сесію, щоб побачити її шлях: запити, виклики інструментів, змінені файли, субагенти й журнал останніх кроків.

<p align="center">
  <img src="docs/assets/agent-journey.jpg" width="860" alt="Одна сесія агента детально">
</p>

У закритому стані нотч показує тонку живу активність: скільки агентів працює, і руку, коли хтось чекає на вас.

<p align="center">
  <img src="docs/assets/island.jpg" width="560" alt="Закритий нотч: один агент чекає, двоє працюють">
</p>

### T3 Code

Натисніть **Підключити** біля T3 Code в Налаштуваннях, і його задачі з'являться серед агентів, хоч би який провайдер їх виконував. Просто з нотча можна:

- дозволити або відхилити запит, один раз чи на всю сесію;
- відповісти на запитання: вибрати варіант або написати своє;
- надіслати наступне повідомлення, зупинити хід або відкрити задачу в T3 Code.

Задача і сесія Claude Code чи Codex під нею показуються як один агент. VoidBar бере в команди `t3` власний ключ, який дає лише читати задачі й керувати ними, і звертається тільки до сервера на цьому Mac. **Відключити** відкликає ключ. VoidBar не пов'язаний із T3 Code.

<details>
<summary><strong>Налаштувати хуки агентів</strong></summary>

VoidBar читає локальну стрічку, яку пише невеликий скрипт-хук. Він зберігає лише короткі знеособлені підсумки (без вмісту файлів і виводу інструментів, секрети замасковано), ніколи не блокує агента й нічого не надсилає в мережу.

Натисніть **Налаштувати** у вкладці «Агенти» або в Налаштуваннях. VoidBar додасть хук у Claude Code і Codex, збереже ваші власні хуки й залишить резервну копію поруч із кожним файлом; **Прибрати** скасовує це. У Codex один раз введіть `/hooks` і довіртеся хуку.

Коли Claude Code просить дозвіл, клацніть нотч: панель покаже всю команду й кнопки «Дозволити» та «Відхилити».

Щоб налаштувати вручну:

1. Скопіюйте [`Scripts/hooks/agent-events.py`](Scripts/hooks/agent-events.py) у `~/.claude/hooks/agent-events.py`.
2. **Claude Code:** у `~/.claude/settings.json` зареєструйте його як command-хук для `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PermissionRequest`, `Notification`, `SubagentStart`, `SubagentStop`, `Stop`, `StopFailure` і `SessionEnd`:

   ```json
   { "hooks": { "PreToolUse": [ { "hooks": [ { "type": "command",
     "command": "/usr/bin/python3 ~/.claude/hooks/agent-events.py claude-cli" } ] } ] } }
   ```

   У налаштуваннях застосунку Claude використовуйте `claude-app` замість `claude-cli`.
3. **Codex:** додайте ті самі події в `~/.codex/hooks.json` з аргументом `codex` і один раз довірте хук через `/hooks` у Codex. До того VoidBar показує сесії Codex з його журналів.

4. Якщо вкладки **Агенти** ще немає в панелі, увімкніть її в **Налаштування → Вкладки**.

Стрічка лежить у `~/Library/Application Support/VoidBar/agents/events.jsonl` і сама обрізається після 2 МБ.

</details>

## Ліміти Claude Code і Codex

<p align="center">
  <img src="docs/assets/limits-tour.gif" width="860" alt="Вкладка лімітів: п'ятигодинні й тижневі ліміти Claude і Codex (демо-дані)">
</p>

П'ятигодинні й тижневі вікна для кожного акаунта Claude на цьому Mac і для Codex, з часом до скидання. Вкладка вмикається в **Налаштування → Вкладки**. Типово — без мережевих запитів і входу:

- **Codex** після кожної відповіді записує ліміти у свої журнали; VoidBar читає найновіший у `~/.codex/sessions`.
- **Claude Code** повідомляє ліміти Pro і Max команді [status line](https://code.claude.com/docs/en/statusline). У вкладці оберіть **Copy setup** і вставте запис `statusLine` у `~/.claude/settings.json`.
- Кнопка **↻** на картці Claude читає точні числа, які показує `/usage`. macOS один раз спитає дозволу прочитати вхід Claude Code з Keychain; VoidBar питає лише після натискання і ніколи не змінює цей вхід. Це той самий ендпоінт, який викликає Claude Code, — не задокументований публічний API.

## Що всередині

<p align="center">
  <img src="docs/assets/overview.jpg" width="860" alt="«Огляд»: червоний годинник із кубиків, агенти й ліміти">
</p>

**«Огляд»** зібраний із вкладок, якими ви користуєтеся: годинник із кубиків, що перебудовується щохвилини, плеєр, агенти й ліміти. Віджети обирають і впорядковують у **Налаштування → Огляд**.

| | |
| --- | --- |
| <img src="docs/assets/media.jpg" alt="Музика"> **Музика** — Now Playing, Apple Music, Spotify і браузери, з обкладинкою й перемоткою. | <img src="docs/assets/sound.jpg" alt="Звук"> **Звук** — вихід, мікрофон і гучність для кожного застосунку. |
| <img src="docs/assets/shelf.jpg" alt="Полиця"> **Полиця** — покладіть файли в нотч, перемкніться, перетягніть куди треба. | <img src="docs/assets/clipboard.jpg" alt="Буфер"> **Буфер** — останні 40 текстів, посилань і файлів, лише в пам'яті. |
| <img src="docs/assets/timer.jpg" alt="Таймер"> **Фокус-таймер** — сесії на 5, 10, 25 і 50 хвилин із денним лічильником. | <img src="docs/assets/translate.jpg" alt="Переклад"> **Переклад** — фреймворк Translation від Apple, без власної хмари. |
| <img src="docs/assets/calendar.jpg" alt="Календар"> **Календар** — найближчі зустрічі й безпечні посилання для Meet, Zoom, Teams. | <img src="docs/assets/weather.jpg" alt="Погода"> **Погода** — зараз, діапазон дня й найближчі години через Open-Meteo. |
| <img src="docs/assets/notes.jpg" alt="Нотатки"> **Нотатки** — постійна чернетка. | <img src="docs/assets/snippets.jpg" alt="Сніпети"> **Сніпети** — пошуковий багаторазовий текст у JSON-файлі. |
| <img src="docs/assets/tasks.jpg" alt="Завдання"> **Завдання** — справи з TickTick. Вставте його приватне календарне посилання в **Налаштування → TickTick**. | <img src="docs/assets/monitor.jpg" alt="Монітор"> **Монітор** — процесор, пам'ять і мережа. |

А ще: **телесуфлер**, перемикач **«не засинати»** у заголовку, англійська й українська мови, запуск під час входу, власний порядок вкладок і вхід через меню-бар на Mac без нотча.

## Встановлення

1. Завантажте `VoidBar-<версія>-arm64.dmg` з [останнього релізу](https://github.com/xand0dev/VoidBar/releases/latest).
2. Відкрийте образ і перетягніть **VoidBar** у **Програми**.
3. Запустіть VoidBar. Іконка з'явиться в меню-барі, а панель відкриватиметься кліком на нотч. Відкриття наведенням вмикається в налаштуваннях.

**Вимоги:** macOS 15 Sequoia або новіша на Apple Silicon. На Intel можна [зібрати з коду](#збірка-з-коду) (не перевірялося). На Mac без нотча панель відкривається з верхнього центру екрана або з іконки в меню-барі.

<details>
<summary><strong>Перший запуск: збірка не нотаризована</strong></summary>

Релізи підписані ad-hoc, але не Apple Developer ID і не нотаризовані, тож macOS попередить, що не може перевірити застосунок:

1. Відкрийте VoidBar і в попередженні оберіть **Готово** (не **Перемістити в Смітник**).
2. Відкрийте **Системні параметри → Приватність і безпека**, прокрутіть до **Безпека** й натисніть **Усе одно відкрити** біля VoidBar.
3. Підтвердьте паролем. Далі застосунок відкриватиметься як звичайно.

Перевірте, що завантаження збігається з опублікованою збіркою:

```bash
shasum -a 256 -c VoidBar-<версія>-arm64.dmg.sha256
```

Образи збирає з тегованого коду [GitHub Actions](.github/workflows/release.yml), який також публікує атестацію походження збірки.

</details>

## Збірка з коду

Потрібні macOS 15+ і Xcode 16+ зі Swift 6.

```bash
git clone https://github.com/xand0dev/VoidBar.git
cd VoidBar
./Scripts/bundle.sh
open build/VoidBar.app
```

Перевірки й такий самий образ, як у релізі:

```bash
swift test
./Scripts/dmg.sh
```

## Приватність

У VoidBar немає аналітики, реклами, акаунтів чи власного сервера. Деякі функції ходять у мережу: погода (`ipapi.co`, потім Open-Meteo), TickTick (ваш приватний iCal), обкладинки Spotify з дозволених CDN, ліміти Claude (лише коли ви натискаєте ↻) і мовні пакети Translation від Apple. Історія буфера — лише в пам'яті; нотатки, сніпети й параметри — на диску. Повна карта — у [PRIVACY.md](PRIVACY.md).

## Як долучитися

- 🐛 **Знайшли баг?** [Створіть issue](https://github.com/xand0dev/VoidBar/issues/new/choose) з версією macOS і моделлю Mac.
- 💡 **Є ідея?** Почніть з [Discussions](https://github.com/xand0dev/VoidBar/discussions).
- 🌍 **Знаєте іншу мову?** Переклади — у `Resources/<мова>.lproj/Localizable.strings`.
- 🧪 **Любите тести?** `swift test` проходить за секунди.

Спершу прочитайте [CONTRIBUTING.md](CONTRIBUTING.md). Також: [Changelog](CHANGELOG.md) · [Підтримка](SUPPORT.md) · [Безпека](SECURITY.md) · [Кодекс поведінки](CODE_OF_CONDUCT.md).

Якщо VoidBar вам корисний — ⭐ допомагає більше, ніж здається.

## Ліцензія

[MIT](LICENSE) © xand0dev
