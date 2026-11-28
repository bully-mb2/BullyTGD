# BullyTGD

BullyTGD counts the Gnome players you and your party kill in World of Warcraft: Forever. Each kill
is announced in chat and, outside instances, as a raid-warning popup, and logged per character
with the victim's name, class and level. As your count grows you climb eleven ranks, from Novice
Gnome Killer at 0 kills to Sick in the head at 10,000. Guildmates running BullyTGD share their counts on a guild scoreboard.

## Usage

Commands:

- `/tgd` opens the window, with your rank, the guild scoreboard, your top victims and the kill log.
- `/tgd top` lists the gnomes you've killed most often.
- `/tgd log` lists your most recent kills.
- `/tgd hiscore` asks your guild for its counts and shows the scoreboard.
- `/tgd help` lists every command.

Options are under Options > AddOns > Bully > BullyTGD, in the window's Options tab, or toggled
with `/tgd opt <name>`:

- **Report kills** (`report`, on): print each kill in chat.
- **Show popups** (`popup`, on): show kills and rank-ups as a raid warning.
- **Popups in instances** (`instance`, off): keep the popups in dungeons, raids and battlegrounds.
- **Minimap button** (`minimap`, off): left-click opens the window, right-click the settings.
