# zapret-unix

[English](README.md) | [Русский](README.ru.md)

Обход блокировок Discord и YouTube на macOS, Linux и BSD — порт
[Flowseal/zapret-discord-youtube](https://github.com/Flowseal/zapret-discord-youtube) на Unix-системы,
построенный на движке [bol-van/zapret](https://github.com/bol-van/zapret) (том самом, портом
которого на Windows является `winws.exe`).

Заменяет десяток `.bat`-файлов и меню `service.bat` из Windows-версии на одну команду (`zapret`,
она же `zapret-unix`) и единый интерактивный интерфейс.

## Важно: ограничение на macOS

Firewall PF в macOS не умеет делать инъекцию пакетов на уровне `divert-packet` — это ограничение
самой Apple, подтверждённое в документации zapret. Из-за этого:

- **Работает на macOS**: обход для TCP/TLS-трафика — обычные сайты, HTTPS-резерв YouTube, текстовый
  чат и веб-версия Discord (`discord.com/app`).
- **НЕ работает на macOS**: голосовые каналы Discord (UDP/STUN) и QUIC-видео YouTube — для них
  нужна инъекция на уровне UDP-пакетов, которая есть только на Linux (`nfqws` + NFQUEUE) и
  FreeBSD/OpenBSD (`dvtws` + ipfw/PF).

Если нужен обход голоса/QUIC — используйте Linux, либо открывайте Discord/YouTube в браузере, где
TCP-обход всё равно помогает HTTPS-резерву.

На **Linux** доступен полный набор стратегий (включая UDP/QUIC), так как `nfqws` — это тот самый
движок, портом которого является `winws.exe`.

## Установка

```sh
git clone https://github.com/Bourbon24k/zapret-unix
cd zapret-unix
./install.sh
```

Установщик сам поставит зависимости для сборки (Xcode CLT на macOS, build-essential +
libnetfilter-queue-dev на Linux), `gum` (для интерфейса), склонирует и собёрёт `bol-van/zapret` из
исходников, и добавит команду `zapret` (и `zapret-unix`) в `PATH`.

## Использование

```sh
zapret-unix              # интерактивный интерфейс
zapret-unix autofix      # подобрать рабочую стратегию автоматически
zapret-unix start        # включить с рекомендуемой стратегией
zapret-unix strategy list
zapret-unix strategy use general-alt
zapret-unix status
zapret-unix stop
zapret-unix logs -f
zapret-unix doctor       # диагностика
```

Если не хочется разбираться, какую стратегию выбрать — просто запустите `zapret-unix autofix`. Он
сам переберёт все стратегии, проверит Discord/YouTube/CDN Discord на каждой и оставит включённой
первую, которая полностью заработала (либо лучшую из найденных, если ни одна не подошла полностью).

### Свои домены/IP

```sh
zapret-unix lists edit-user
```

Откроются в `$EDITOR`: `list-general-user.txt` (домены, которые нужно обходить дополнительно),
`list-exclude-user.txt` (домены-исключения) и `ipset-exclude-user.txt` (IP/подсети-исключения).
Обновить встроенные списки (без потери своих правок) — `zapret-unix lists update`.

### Автозапуск

```sh
zapret-unix autostart on    # launchd на macOS, systemd на Linux
zapret-unix autostart off
```

## Как это работает

- **Linux**: `nfqws` (движок zapret на основе NFQUEUE — тот же код, портом которого является
  `winws.exe`) запускается как демон; `iptables` заворачивает нужные TCP/UDP-порты в NFQUEUE.
  Стратегии в `strategies/linux/*.conf` — практически дословный перевод цепочек аргументов из
  `general*.bat` оригинального репозитория.
- **macOS**: `tpws` (прозрачный TCP-прокси из zapret) запускается от root; правила PF `rdr-to`
  заворачивают TCP 80/443/2053/2083/2087/2096/8443 в него (по примеру для macOS из
  [документации zapret по BSD](https://github.com/bol-van/zapret/blob/master/docs/bsd.en.md#macos)).
  Стратегии в `strategies/macos/*.conf` используют собственный набор приёмов tpws —
  split/disorder/tlsrec/oob. Это не буквальный перевод Windows-стратегий (у tpws нет инъекции
  поддельных raw-пакетов), а попытка добиться похожего эффекта для TCP/TLS-трафика.
- Списки хостов/ipset в `strategies/common/` взяты как есть из zapret-discord-youtube.

## Решение проблем

- Сначала **`zapret-unix doctor`** — проверяет, собран ли движок, на месте ли списки, применены
  ли правила PF/iptables и запущен ли демон.
- **Сайт перестал открываться после включения обхода**: добавьте его в `list-exclude-user.txt`
  через `zapret-unix lists edit-user`.
- **На macOS обход перестаёт работать после включения «Общего доступа к интернету»**: правила PF
  сбрасываются — выполните `zapret-unix restart`.
- **Стратегия, которая раньше работала, перестала**: провайдеры со временем обновляют DPI.
  Запустите `zapret-unix autofix` ещё раз или выберите другую стратегию вручную.
- **Права**: `tpws`/`nfqws` и изменение правил firewall требуют root; `zapret-unix` запрашивает
  `sudo` точечно для конкретных действий, а не требует запускать всю программу от root.

## Удаление

```sh
zapret-unix stop
zapret-unix autostart off
zapret-unix uninstall
rm $(command -v zapret-unix) $(command -v zapret)   # убрать симлинки из PATH
```

## Благодарности

- [bol-van/zapret](https://github.com/bol-van/zapret) — собственно движок обхода DPI.
- [Flowseal/zapret-discord-youtube](https://github.com/Flowseal/zapret-discord-youtube) —
  стратегии и списки хостов, на основе которых сделаны пресеты этого проекта.
