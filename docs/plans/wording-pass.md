# The online screens' wording pass

The text added with the online work (PvP, the Battle log, the league, alliances, alliance chat and unit
donations) sounded stilted. It avoided contractions, used literary phrasing, and made up its own words where
mobile strategy games already have a standard one ("put out" for kick, "line" for message, "reading" for
loading). This pass listed every player-facing line of that work, rewrote each in standard game wording,
reviewed each rewrite line by line, and put the result into the game (2026-12-28). A second read the same day
changed the spelling to American and reworded four more lines.

**456 lines: 283 rewritten, 162 kept, 11 new.** A kept line already read normally, or is a number format or a
symbol. `\n` in a cell is a line break inside the text; `%s` and `%d` stand for what the game fills in (a name,
a number, a time).

## The voice

- Plain, standard game wording, in as few words as possible, with contractions.
- Use the standard word even when it is boring: Loading, Retry, Cancel, Send, Join, Leave, Kick, Promote,
  Demote, Disband, Request, Donate, Message, Chat.
- Buttons are verbs of one or two words. Errors say what is wrong, and what to do only when that helps.
  Confirmations ask a plain question and give the consequence in one short sentence.
- American spelling: "Defense", "Color", "Canceling...".
- ASCII only, three periods for an ellipsis.

## The words

| Thing | Word | Was |
|---|---|---|
| Asking to enter a closed alliance | Request to join, Request sent | Ask to join, You have asked to join |
| Withdrawing that | Cancel request | Take it back |
| Answering a join request | Accept, Decline | Accept, Refuse |
| Removing a member | Kick | Put out |
| Handing over leadership | Make leader | Pass the lead |
| Ending an alliance | Disband | Leave and end it |
| An alliance's join setting | Open, Request only | Anyone, By asking |
| What is written in chat | Message | line |
| The alliance's chat | Chat | room |
| A failed message | Not sent, Retry, Delete | It was not said, Send again, Remove |
| Asking for units | Request, %s requested units | asks for units |
| Giving units | Donate, Donating..., Donated | Give, Giving, gave |
| Fetching anything | Loading... | Reading the ... |
| A fetch that failed | Couldn't load ... | ... could not be read |
| No server | Can't reach the server | The server cannot be reached |
| A used revenge | Revenge used | Revenged |
| The league's reward | Win bonus | League bonus |
| A player's league on the map and target sheet | its name (Prospector) | Tier 3 |


## A. Refusals, news and status lines

One line for every reason the rules or the server can give, the alliance news toasts, the chat's system lines and the status chips. `src/game/online_text.gd`. 94 rewritten, 32 kept, 1 new.

| ID | Where it shows | Before | After | |
|---|---|---|---|---|
| A-001 | Scout/attack refused: target sheet strip (upper case), toast from Attack and from Revenge | This player is shielded | Player is shielded | rewritten |
| A-002 | Scout/attack refused: target sheet strip (upper case), toast from Attack and from Revenge | This player is under attack | Player is under attack | rewritten |
| A-003 | Scout/attack refused: target sheet strip (upper case), toast from Attack and from Revenge | This player is online | Player is online | rewritten |
| A-004 | Scout/attack refused: target sheet strip (upper case), toast from Attack and from Revenge | This player is out of range | Player's level is out of range | rewritten |
| A-005 | Scout/attack refused: target sheet strip (upper case), toast from Attack and from Revenge | This player has moved on | Can't attack this player now | rewritten |
| A-006 | Toast from Revenge | That attack is no longer in your log | Revenge no longer available | rewritten |
| A-007 | Toast from Revenge | You have had your revenge | Revenge already used | rewritten |
| A-008 | Toast from Revenge | It is too late for revenge | Revenge expired | rewritten |
| A-009 | Toast from Revenge | A revenge cannot be avenged | No revenge on revenge attacks | rewritten |
| A-010 | Scout/attack refused: target sheet strip (upper case), toast from Attack and from Revenge | Your Command Center is too low | Upgrade your Command Center first | rewritten |
| A-011 | Toast from Attack | Train some units first | (same) | kept |
| A-012 | Toast from Attack, Revenge and Donate while an earlier attack is not settled | You have an attack under way | Still confirming your last attack | rewritten |
| A-013 | Toast on an online action while raids on the base are still being fought | Your base is under attack | (same) | kept |
| A-014 | Toast from the debug Raid button, when no simulated player is in reach | Nobody can raid your base yet | No raiders available | rewritten |
| A-015 | Scout/attack refused (not normally reachable) | This is your own base | That's your own base | rewritten |
| A-016 | Toast when an attack fails to start; result strip after "This attack didn't count: " | This base is another player's | Base linked to another account | rewritten |
| A-017 | Online action on a server without the online rules | Online play is not available | Online play unavailable | rewritten |
| A-018 | Toast when an attack fails to start | The attack was not accepted | Couldn't start the attack | rewritten |
| A-019 | Toast when an attack fails to start; result strip after "This attack didn't count: " | The attack was not accepted | Couldn't verify the battle | rewritten |
| A-020 | Closing an attack before its time (not normally reachable) | The attack is not over yet | Attack still in progress | rewritten |
| A-021 | Toast from Replay in the Battle log | That battle was never fought | No replay for this battle | rewritten |
| A-022 | Scout/attack: no such player. Replay: no such battle. Toast or target sheet | This player is gone | Player not found | rewritten |
| A-023 | Anywhere: toast, League and Alliance panels, chat, donate sheet | The server cannot be reached | Can't reach the server | rewritten |
| A-024 | As offline | The server cannot be reached | Can't reach the server | rewritten |
| A-025 | As offline (session lost) | The server cannot be reached | Can't reach the server | rewritten |
| A-026 | Toast on any online action | Update the game to play online | (same) | kept |
| A-027 | Base sync refusal: toast on any online action, result strip after "This attack didn't count: " | Your online base is another version | Your base is out of sync | rewritten |
| A-028 | Base sync refusal: toast on any online action, result strip after "This attack didn't count: " | Another device is online | Signed in on another device | rewritten |
| A-029 | Toast when an attack fails to start; result strip after "This attack didn't count: "; donation on its way when the base is replaced | Another base took its place | Your base was replaced | rewritten |
| A-030 | Base sync refusal: toast on any online action, result strip after "This attack didn't count: " | The server has no base of yours | Your base hasn't synced yet | rewritten |
| A-031 | Base sync refusal: toast on any online action, result strip after "This attack didn't count: " | The server did not take your base | Couldn't sync your base | rewritten |
| A-032 | Base sync refusal: toast on any online action, result strip after "This attack didn't count: " | Your base is ahead of the server | Check your device's date and time | rewritten |
| A-033 | System map status chip; Alliance, League and chat with no session | The server's clock and this device's disagree | Check your device's date and time | rewritten |
| A-034 | Alliance panel (Join, Create); chat note on Request | Build an Alliance Beacon first | (same) | kept |
| A-035 | Joining, creating, or accepting someone who has joined elsewhere | Already in an alliance | (same) | kept |
| A-036 | Toast after an alliance action; chat; donations | You are in no alliance | You're not in an alliance | rewritten |
| A-037 | Toast or list message when an alliance can't be opened | That alliance is gone | Alliance not found | rewritten |
| A-038 | Create alliance form, reason by the button and under the field (length or characters) | That name will not do | Enter a valid name | rewritten |
| A-039 | Toast after an alliance action (Create) | That name is taken | Name already taken | rewritten |
| A-040 | Create alliance form, reason by the button and under the field (length or characters) | That description will not do | Enter a valid description | rewritten |
| A-041 | A forbidden word in a name, a description or a chat message | That word is not allowed here | That word isn't allowed | rewritten |
| A-042 | Toast after an alliance action (Create) | Choose another emblem | (same) | kept |
| A-043 | Create alliance form | Not enough resources | (same) | kept |
| A-044 | Toast after an alliance action (Create); donation | Your base has changed. Try again | Your base changed. Try again | rewritten |
| A-045 | Toast after an alliance action (Create: the new alliance's id is in use) | That did not work. Try again | Couldn't create the alliance. Try again | rewritten |
| A-046 | Alliance panel beside Join; toast on Join and Accept | The alliance is full | Alliance is full | rewritten |
| A-047 | Toast after an alliance action (Request) | You have asked already | Request already sent | rewritten |
| A-048 | Alliance panel beside Request; toast: the player has reached their own request limit | You are asking enough alliances | Too many pending requests | rewritten |
| A-049 | Toast after an alliance action (Request: that alliance's list is full) | Too many are asking to join | That alliance has too many requests | rewritten |
| A-050 | Toast: an officer answers a request that was withdrawn, or the player cancels one already answered | They no longer ask to join | Request already closed | rewritten |
| A-051 | Toast after an alliance action (Kick, Promote, Demote) | They are no longer a member | They're no longer a member | rewritten |
| A-052 | Toast after an alliance action | Your role does not allow that | You don't have permission | rewritten |
| A-053 | Toast after an alliance action (not normally reachable) | Not with yourself | Can't do that to yourself | rewritten |
| A-054 | Toast after an alliance action (Make leader on a plain member) | Make them an officer first | (same) | kept |
| A-055 | Toast after an alliance action (Leave as the leader of others) | Pass the lead first | Make someone else leader first | rewritten |
| A-056 | Toast after an alliance action (not normally reachable) | There is no such role | That role doesn't exist | rewritten |
| A-057 | Chat: note under the field while typing; reason on the player's failed message | That cannot be written here | That character isn't allowed | rewritten |
| A-058 | Chat: reason on the player's failed message | Too fast. Wait a little | Sending too fast | rewritten |
| A-059 | Chat: reason on the player's failed message | That has been said | Already sent | rewritten |
| A-060 | Chat: reason on the player's failed message | The room is not open yet | Chat isn't ready yet | rewritten |
| A-061 | Chat: note after Request is refused by the server | You asked a short while ago | Can't request again yet | rewritten |
| A-062 | Chat: note on Request | Your Beacon is full | (same) | kept |
| A-063 | Donation refused: on the donate sheet, or a toast when it is closed (not normally reachable) | That is your own request | That's your own request | rewritten |
| A-064 | Donation refused: on the donate sheet, or a toast when it is closed | You have given for this one | You already donated | rewritten |
| A-065 | Donation refused: on the donate sheet, or a toast when it is closed | There is no room left | Request already filled | rewritten |
| A-066 | Donation refused: on the donate sheet, or a toast when it is closed | Choose the units to give | Choose units to donate | rewritten |
| A-067 | Donate sheet, live while too much is chosen | That is more than there is room for | Too many units | rewritten |
| A-068 | Donation refused: on the donate sheet, or a toast when it is closed | You do not have that many | Not enough units | rewritten |
| A-069 | Donation refused: on the donate sheet, or a toast when it is closed (they are on an expedition) | Those units are in a battle | Those units are in battle | rewritten |
| A-070 | Donation refused: on the donate sheet, or a toast when it is closed | Your last gift is on its way | Still sending your last donation | rewritten |
| A-071 | Toast when another member did it | You are in %s now | You joined %s | rewritten |
| A-072 | Toast when another member did it | %s did not take you in | %s declined your request | rewritten |
| A-073 | Toast when another member did it | %s has put you out | You were kicked from %s | rewritten |
| A-074 | Toast when another member did it | You are an officer of %s now | You're now an officer of %s | rewritten |
| A-075 | Toast when another member did it | You are no longer an officer of %s | You're no longer an officer of %s | rewritten |
| A-076 | Toast when another member did it | You lead %s now | You're now the leader of %s | rewritten |
| A-077 | Toast when another member did it | %s is no more | %s was disbanded | rewritten |
| A-078 | System map status chip, Alliance panel and chat, once the sync has stopped | Your online base is another version | Your base is out of sync | rewritten |
| A-079 | System map status chip, Alliance panel and chat, once the sync has stopped | Another device is online | Signed in on another device | rewritten |
| A-080 | System map status chip, Alliance panel and chat, once the sync has stopped | This version is too old | Update required | rewritten |
| A-081 | System map status chip, Alliance panel and chat, once the sync has stopped, for any other reason | The server refused your base | Couldn't sync your base | rewritten |
| A-082 | System map status chip, Alliance panel and chat, once the sync has stopped, after the reason | You play offline | Playing offline | rewritten |
| A-083 | Any alliance or chat-panel failure with no line of its own | That did not work | Something went wrong | rewritten |
| A-084 | Toast to the leader and officers | %s asks to join your alliance | %s wants to join your alliance | rewritten |
| A-085 | Toast to the leader and officers, several at once | %s and %d more ask to join | %s and %d more want to join | rewritten |
| A-086 | Chat note or donate sheet: the request ran out, or its owner left | That request is over | Request closed | rewritten |
| A-087 | Any donation failure with no line of its own | That did not work | Something went wrong | rewritten |
| A-088 | Donated units in a chat message | a %s | (same) | kept |
| A-089 | Donated units in a chat message | %d %ss | (same) | kept |
| A-090 | Donated units in a chat message, past three kinds | %d more | (same) | kept |
| A-091 | Donated units in a chat message | %s and %s | (same) | kept |
| A-092 | Chat: system message | %s joined | (same) | kept |
| A-093 | Chat: system message | %s was let in by %s | %s was accepted by %s | rewritten |
| A-094 | Chat: system message | %s left | (same) | kept |
| A-095 | Chat: system message | %s was put out by %s | %s was kicked by %s | rewritten |
| A-096 | Chat: system message | %s is an officer now | %s is now an officer | rewritten |
| A-097 | Chat: system message | %s leads the alliance now | %s is now the leader | rewritten |
| A-098 | Title of the player's own request card in chat | You ask for units | You requested units | rewritten |
| A-099 | Title of another member's request card in chat | %s asks for units | %s requested units | rewritten |
| A-100 | Chat: system message for a donation | %s gave %s %s | %s donated %s to %s | rewritten |
| A-101 | Chat: system message for a donation, giver | You | (same) | kept |
| A-102 | Chat: system message for a donation, receiver | you | (same) | kept |
| A-103 | Alliance panel and chat: reason, then "Playing offline" | %s\n%s | (same) | kept |
| A-104 | Alliance panel, chat | Connecting | Connecting... | rewritten |
| A-105 | Alliance panel, chat with no session | The server cannot be reached | Can't reach the server | rewritten |
| A-106 | System map status chip: reason, then "Playing offline" | %s. %s | (same) | kept |
| A-107 | System map status chip | Connecting | Connecting... | rewritten |
| A-108 | System map status chip | Offline | (same) | kept |
| A-109 | System map status chip, below the level at which players can be attacked | Players from Command Center %d | Reach CC %d to attack players | rewritten |
| A-110 | System map status chip, counts down | New players in %s | (same) | kept |
| A-111 | System map status chip | Looking for players | Finding players... | rewritten |
| A-112 | Battle result strip (": " and the reason after it) or toast (line break and the reason) | This attack did not count | This attack didn't count | rewritten |
| A-113 | The reason, for a code with no line | The server did not take it | Something went wrong | rewritten |
| A-114 | Toast for a settled attack | %+d league points | (same) | kept |
| A-115 | Toast for an attack that was not settled | Attack on %s did not count\n%s | Attack on %s failed\n%s | rewritten |
| A-116 | Toast for a settled attack, one per resource | +%s %s | (same) | kept |
| A-117 | Toast for a settled attack | Attack on %s: %d %s, %d%%\n%s | (same) | kept |
| A-118 | Same toast | star | (same) | kept |
| A-119 | Same toast | stars | (same) | kept |
| A-120 | Target sheet, by Attack, while the player has a shield | Attacking ends your shield | (same) | kept |
| A-121 | Target sheet, by Attack, while the player has a shield | Attacking takes %s off your shield | Attacking cuts your shield by %s | rewritten |
| A-122 | Number on the Alliance button and the Chat and Requests tabs | 99+ | (same) | kept |
| A-123 | Battle log cards, chat messages, closed request cards | Just now | (same) | kept |
| A-124 | Battle log cards, chat messages, closed request cards | %dm ago | (same) | kept |
| A-125 | Battle log cards, chat messages, closed request cards | %dh ago | (same) | kept |
| A-126 | Battle log cards, chat messages, closed request cards | %dd ago | (same) | kept |
| A-127 | Map chip and panels when the server has no online rules | (falls back to "The server refused your base") | Online play unavailable | new |

## B. Attack flow and base screen

Toasts, the target sheet, the map's labels, the battle result and the deploy bar. `main.gd`, `hud.gd`, `target_sheet.gd`, `system_map.gd`, `battle_hud.gd`. 28 rewritten, 28 kept, 0 new.

| ID | Where it shows | Before | After | |
|---|---|---|---|---|
| B-001 | Toast: Replay pressed on an expedition raid that can't be replayed | That battle can't be replayed | Replay unavailable | rewritten |
| B-002 | Toast: Attack on an outpost while every unit is spent in an attack the server hasn't confirmed | Every unit is out on an attack\nuntil the server settles it | All units are busy\nStill confirming your last attack | rewritten |
| B-003 | Toast: Attack on an outpost with units being donated and none left | The last of your units are on their way\nto your alliance | All units are busy\nSending your donation... | rewritten |
| B-004 | Toast: another battle, replay or revenge pressed while an attack on a player is starting | Your army is setting off | Your attack is starting | rewritten |
| B-005 | Toast: Attack on a player with no units | Train some units first | (same) | kept |
| B-006 | Toast: the server started the attack but the battle couldn't open here | The battle could not be opened | Couldn't start the attack | rewritten |
| B-007 | Toast: starting an attack failed, for a code OnlineText has no words for (fallback argument) | The attack could not begin | Couldn't start the attack | rewritten |
| B-008 | Separator passed to OnlineText.not_counted, for the result's red strip | :  | (same) | kept |
| B-009 | Separator passed to OnlineText.not_counted, for a toast | \n | (same) | kept |
| B-010 | (none of its own: the toast's text is all OnlineText.outcome's) | - | (same) | kept |
| B-011 | Toast: the fetched replay was fought under another version's rules | That battle was fought under older rules | Replay is from an older version | rewritten |
| B-012 | Toast: a fetched replay won't open | That battle can't be replayed | Replay unavailable | rewritten |
| B-013 | Toast: fetching a replay failed (fallback argument) | That battle can't be replayed | Replay unavailable | rewritten |
| B-014 | Toast: the dev button's raid failed (fallback argument) | No raid came | Raid failed | rewritten |
| B-015 | Toast: Revenge pressed and the raider can't be attacked, for a code with no words (fallback argument) | Revenge is not possible now | Revenge unavailable | rewritten |
| B-016 | Alliance Beacon's info panel, stat row label | Reinforcements | (same) | kept |
| B-017 | The same row as one line of detail text ("Reinforcements 36 / 40") | Reinforcements  | (same) | kept |
| B-018 | The row's figure | %d / %d | (same) | kept |
| B-019 | Under the row, count beside each unit's picture ("x3") | %s%d | (same) | kept |
| B-020 | Base screen, top right button | LOG | (same) | kept |
| B-021 | Base screen, bottom left button | ALLIANCE | (same) | kept |
| B-022 | Dev row button | Raid me | (same) | kept |
| B-023 | Target sheet's main button | ATTACK | (same) | kept |
| B-024 | The same button while the attack is starting | SETTING OFF | STARTING... | rewritten |
| B-025 | Target sheet, in the loot's place while the player's base is fetched | SCOUTING THE BASE... | SCOUTING... | rewritten |
| B-026 | Target sheet, under LOOT once scouting failed | Not scouted | Unknown | rewritten |
| B-027 | Target sheet over Back: why scouting failed, for a code with no words | THIS BASE CANNOT BE SCOUTED NOW | CAN'T SCOUT THIS BASE | rewritten |
| B-028 | Target sheet, a base with nothing to take | No loot | (same) | kept |
| B-029 | Target sheet, strip on the minimap of a player's base | TIER %d | %s (the league's name in capitals: PROSPECTOR) | rewritten |
| B-030 | Target sheet, a player's fourth tile, under the figure | League points | (same) | kept |
| B-031 | Target sheet, an outpost's fourth tile while waiting | Unprotected Storages | (same) | kept |
| B-032 | Target sheet, tile labels while waiting | Defences / Walls / Storages | Defenses / Walls / Storages | rewritten |
| B-033 | Target sheet, an outpost's fourth tile | Unprotected Storage / Unprotected Storages | (same) | kept |
| B-034 | Target sheet, third tile | Defence / Defences, Wall / Walls, Storage / Storages | Defense / Defenses, Wall / Walls, Storage / Storages | rewritten |
| B-035 | System map, a player's planet label, second line | CC %d · Tier %d | CC %d · %s (the league's name: CC 10 · Prospector) | rewritten |
| B-036 | System map, a player's planet label, beside the league mark | %s points | (same) | kept |
| B-037 | Not drawn: the owner field of a player's target, which no label reads | Player | (same) | kept |
| B-038 | Yellow strip on a replay's result, when it ended differently from the battle | Not how the battle ended when it was fought | Replay doesn't match the original battle | rewritten |
| B-039 | Paper strip on an attack's result until the server answers | Being confirmed... | Confirming result... | rewritten |
| B-040 | Replay's top bar button | Exit | (same) | kept |
| B-041 | Battle's top bar button | End | (same) | kept |
| B-042 | Plate over a replay | Replay | (same) | kept |
| B-043 | Replay's result, its one button | Back | (same) | kept |
| B-044 | Battle's result button | Return to base | (same) | kept |
| B-045 | Deploy card, chip at the top left: how many of the units left are Reinforcements | %d LENT | %d ALLIED | rewritten |
| B-046 | Result banner | VICTORY / DEFEAT | (same) | kept |
| B-047 | Result, heading over the loot | LOOT / LOOT KEPT | (same) | kept |
| B-048 | Yellow strip on a confirmed attack; also ends B-049 to B-051 | %+d league points | (same) | kept |
| B-049 | Red strip: the attack was closed before its result arrived; league points follow | Too late to count:  | Attack timed out:  | rewritten |
| B-050 | Red strip: the server couldn't accept the battle; league points follow | The server refused this:  | Attack rejected:  | rewritten |
| B-051 | Yellow strip: the server's result differs from the one shown and replaced it; league points follow | The server corrected this:  | Result updated:  | rewritten |
| B-052 | Result, heading over the loot when a league bonus is in it | LOOT AND LEAGUE BONUS | LOOT + WIN BONUS | rewritten |
| B-053 | Result banner for an attack that doesn't count | NO RESULT | (same) | kept |
| B-054 | The same result, heading over the empty loot | NOTHING TAKEN | NO LOOT | rewritten |
| B-055 | The same result, heading over the units, which weren't spent | ARMY BACK HOME | ARMY RETURNED | rewritten |
| B-056 | Result, heading over the units | ARMY DEPLOYED / NO UNITS DEPLOYED | (same) | kept |

## C. Battle log, defense report, league

`battle_log.gd`, `battle_log_row.gd`, `defense_report.gd`, `league_panel.gd`, and the league names in `data/online.json`. 15 rewritten, 34 kept, 0 new.

| ID | Where it shows | Before | After | |
|---|---|---|---|---|
| C-001 | Battle log card, button that plays the battle back | Replay | (same) | kept |
| C-002 | The same card's Replay (battle being fetched) or Revenge (raider being looked up), disabled | Loading | (same) | kept |
| C-003 | Card of a defense that can be avenged, button | Revenge | (same) | kept |
| C-004 | The same card once revenge has been used, yellow strip in the button's place | Revenged | Revenge used | rewritten |
| C-005 | Battle log with no battles, heading | No battles yet | (same) | kept |
| C-006 | Battle log with no battles, line under the heading | Raid a colony from Expedition and the battle is kept here. | Your attacks and defenses will show up here | rewritten |
| C-007 | Battle log panel, title | Battle log | (same) | kept |
| C-008 | Card header, destruction figure | %d%% | (same) | kept |
| C-009 | Card header, word under the figure | destroyed | (same) | kept |
| C-010 | Defense card, loot row when nothing was lost | Nothing lost | (same) | kept |
| C-011 | Raid or attack card, loot row when nothing was taken | No loot | (same) | kept |
| C-012 | Red strip beside a grayed Replay: the game's battle rules have changed since, so it can't be replayed | Fought under\nolder rules | Older game\nversion | rewritten |
| C-013 | Card line under the opponent's name, tag for a revenge attack (made or received) | Revenge | (same) | kept |
| C-014 | Same line, tag for an attack on this player's base | Defence | Defense | rewritten |
| C-015 | Same line, tag for this player's attack on another player | Player | Attack | rewritten |
| C-016 | Same line, tag and league points won or lost | %s · %+d points | (same) | kept |
| C-017 | Card title of a raid with no colony on record | Enemy base | (same) | kept |
| C-018 | Card line of a raid, after RaidTargets.OUTPOST_OWNER ("Rival colony", not in this area) | · CC %d | (same) | kept |
| C-019 | Defense report, title | While you were away | (same) | kept |
| C-020 | Defense report, in place of the losses | Nothing was taken | Nothing lost | rewritten |
| C-021 | Defense report, button | Close | (same) | kept |
| C-022 | Defense report, button that opens the log | Battle log | (same) | kept |
| C-023 | Defense report, league points won or lost over all the attacks | %+d league points | (same) | kept |
| C-024 | Defense report, heading line (one attack; the start of the line for more) | Your base was attacked | (same) | kept |
| C-025 | Added to C-024 for two attacks | twice | (same) | kept |
| C-026 | Added to C-024 for three or more attacks | %d times | (same) | kept |
| C-027 | Defense report, strip with the shield icon, counting down; a duration follows ("9h 27m") | Shield up for | Shield: | rewritten |
| C-028 | League panel, tab with the top players | Top | (same) | kept |
| C-029 | League panel, tab with the players ranked around this one | Around me | My rank | rewritten |
| C-030 | League panel while the board loads | Reading the league | Loading... | rewritten |
| C-031 | League panel when the board failed to load, above Retry | The league could not be read | Couldn't load the league | rewritten |
| C-032 | League panel for a player below the minimum Command Center: in the list's place on My rank, in the rank's place on Top | Reach Command Center %d\nto stand in the league | Reach Command Center %d\nto get ranked | rewritten |
| C-033 | League panel, the player's points | %s points | (same) | kept |
| C-034 | Under the progress bar: points left, next league's name | %s points to %s | (same) | kept |
| C-035 | In its place, in the last league | The highest league | Highest league | rewritten |
| C-036 | Under "Win bonus": what a won attack pays in this league. 3 stars pay all of it, 1 or 2 stars a share (34%, 67%) | %d%% of your storage for three stars | Up to %d%% of your storage capacity | rewritten |
| C-037 | The line below: the next league's name and bonus | Next league, %s: %d%% | %s league: up to %d%% | rewritten |
| C-038 | League panel, the player's position on the board | Place %s | Rank %s | rewritten |
| C-039 | League panel, failed: C-031, then the reason from OnlineText | %s\n%s | (same) | kept |
| C-040 | League panel, title | League | (same) | kept |
| C-041 | League panel, heading over the bonus | Win bonus | (same) | kept |
| C-042 | League panel, failed: button | Retry | (same) | kept |
| C-043 | Board row, the player's Command Center | CC %d | (same) | kept |
| C-044 | League name: league panel, board rows | Drifter | (same) | kept |
| C-045 | League name: league panel, board rows | Prospector | (same) | kept |
| C-046 | League name: league panel, board rows | Raider | (same) | kept |
| C-047 | League name: league panel, board rows | Marshal | (same) | kept |
| C-048 | League name: league panel, board rows | Warlord | (same) | kept |
| C-049 | League name: league panel, board rows | Sovereign | (same) | kept |

## D. Alliance panel

Tabs, buttons, states, dialogs, the create form and settings. `alliance_panel.gd`, `alliance_list.gd`, `alliance_form.gd`, `alliance_link.gd`. 57 rewritten, 36 kept, 0 new.

| ID | Where it shows | Before | After | |
|---|---|---|---|---|
| D-001 | Create tab, under the name field; also what a bad name breaks | %d to %d letters, digits, spaces and %s | %d-%d letters, numbers, spaces or %s | rewritten |
| D-002 | Create and Settings tabs, label left of the two choices | Who may join | Join type | rewritten |
| D-003 | First choice button | Anyone | Open | rewritten |
| D-004 | Second choice button | By asking | Request only | rewritten |
| D-005 | Create tab, reason beside the disabled Create button when the name is empty | Give it a name | Enter a name | rewritten |
| D-006 | Create tab, name length counter | %d / %d | (same) | kept |
| D-007 | Create and Settings, description length counter | %d / %d | (same) | kept |
| D-008 | Create tab, name field placeholder | Name | (same) | kept |
| D-009 | Create and Settings, description field placeholder | What it is about | Description | rewritten |
| D-010 | Create tab, button that steps the emblem's picture | Mark | Symbol | rewritten |
| D-011 | Create tab, button that steps the emblem's color | Colour | Color | rewritten |
| D-012 | Create tab, submit button | Create | (same) | kept |
| D-013 | Settings tab, submit button | Save | (same) | kept |
| D-014 | Toast after the leader saves the settings | Saved | (same) | kept |
| D-015 | Any list that failed to load, button under the message | Retry | (same) | kept |
| D-016 | Tab: browse and search alliances (not in one) | Find | (same) | kept |
| D-017 | Tab: alliances the player has requested to join (not in one) | Asked | Requests | rewritten |
| D-018 | Tab: create an alliance (not in one) | Create | (same) | kept |
| D-019 | Tab: the roster | Members | (same) | kept |
| D-020 | Tab: the chat | Chat | (same) | kept |
| D-021 | Tab with a count, "Requests 3" | (tab name) + " " + count | (same) | kept |
| D-022 | Tab: people wanting to join (leader and officers) | Requests | (same) | kept |
| D-023 | Tab: alliance settings (leader) | Settings | (same) | kept |
| D-024 | Roster row, role column | Leader | (same) | kept |
| D-025 | Roster row, role column | Officer | (same) | kept |
| D-026 | Roster row, role column | Member | (same) | kept |
| D-027 | Find and Requests (not in one) tabs while the list is fetched | Reading the alliances | Loading... | rewritten |
| D-028 | Members, join requests, or a viewed alliance's roster while fetched | Reading the alliance | Loading... | rewritten |
| D-029 | Find tab, a name search with no result | No alliance of that name | No alliances found | rewritten |
| D-030 | Find tab with no search, none exist | There are no alliances yet | No alliances yet | rewritten |
| D-031 | Player's Requests tab, empty | You have not asked to join any | No pending requests | rewritten |
| D-032 | Officers' Requests tab, empty | Nobody asks to join | No join requests | rewritten |
| D-033 | Find tab or player's Requests tab, load failed; the reason follows on the next line, Retry below | The alliances could not be read | Couldn't load alliances | rewritten |
| D-034 | One alliance's roster or join requests, load failed | The alliance could not be read | Couldn't load the alliance | rewritten |
| D-035 | Chat tab, note over the message field after a donation went through | Your units are given | Units donated | rewritten |
| D-036 | Left side of the panel for a player in no alliance | You are in no alliance.\n\nFind one to join, or create your own. | You're not in an alliance.\n\nJoin one or create your own. | rewritten |
| D-037 | Join button while working | Joining | Joining... | rewritten |
| D-038 | Request button while working | Asking | Requesting... | rewritten |
| D-039 | Cancel request button while working | Taking back | Canceling... | rewritten |
| D-040 | Leave button while working, also after a Disband | Leaving | Leaving... | rewritten |
| D-041 | Create button while working | Creating | Creating... | rewritten |
| D-042 | Save button while working | Saving | Saving... | rewritten |
| D-043 | Accept button on a join request while working | Accepting | Accepting... | rewritten |
| D-044 | Decline button on a join request while working | Refusing | Declining... | rewritten |
| D-045 | Kick button while working | Putting out | Kicking... | rewritten |
| D-046 | Promote button while working | Promoting | Promoting... | rewritten |
| D-047 | Demote button while working | Demoting | Demoting... | rewritten |
| D-048 | Make leader button while working | Passing | Promoting... | rewritten |
| D-049 | Left side, no alliance and no Beacon: D-036, then the reason | %s\n\n%s. | (same) | kept |
| D-050 | Left side, the alliance's points | %s points | (same) | kept |
| D-051 | Left side, member count | %d of %d members | (same) | kept |
| D-052 | Left side, under the member count: an open alliance | Anyone may join | Open to everyone | rewritten |
| D-053 | Left side, under the member count: a closed alliance | Joined by asking | Request only | rewritten |
| D-054 | Viewed alliance, main button, request pending | Take it back | Cancel request | rewritten |
| D-055 | Viewed alliance, main button, open alliance | Join | (same) | kept |
| D-056 | Viewed alliance, main button, closed alliance | Ask to join | Request to join | rewritten |
| D-057 | Viewed alliance, note above "Cancel request" | You have asked to join | Request sent | rewritten |
| D-058 | Failed list: what failed, then why | %s\n%s | (same) | kept |
| D-059 | Confirmation, canceling button | No | Cancel | rewritten |
| D-060 | The only button on the leader's "can't leave" message | Close | (same) | kept |
| D-061 | Leave confirmation, title (officer or member) | Leave %s? | (same) | kept |
| D-062 | Leave confirmation, body | You can join again if it takes you. | Open: You can rejoin later. / Request only: You'll need to request to join again. | rewritten |
| D-063 | Leave confirmation, confirming button | Leave | (same) | kept |
| D-064 | Leader with other members taps Leave: title (only a Close button) | You lead %s | Can't leave %s yet | rewritten |
| D-065 | Same, body | Pass the lead to an officer first. A member who is no officer has to be made one before. | Make an officer the leader first. No officers yet? Promote a member. | rewritten |
| D-066 | Last member taps Leave: title | Leave and end %s? | Disband %s? | rewritten |
| D-067 | Same, body | You are its last member. It ends as you go, and what it cost does not come back. | You're the only member, so leaving disbands it. The creation cost isn't refunded. | rewritten |
| D-068 | Same, confirming button | Leave and end it | Disband | rewritten |
| D-069 | Make leader confirmation, title | Pass the lead to %s? | Make %s the leader? | rewritten |
| D-070 | Same, body | They lead the alliance from then on, and you are an officer. Only they can give it back. | You'll become an officer. Only the new leader can undo this. | rewritten |
| D-071 | Same, confirming button | Pass the lead | Make leader | rewritten |
| D-072 | Kick confirmation, title | Put %s out? | Kick %s? | rewritten |
| D-073 | Same, body | They can ask to join again, or join while anyone may. | Open: They can rejoin later. / Request only: They'll need to request to join again. | rewritten |
| D-074 | Same, confirming button | Put out | Kick | rewritten |
| D-075 | Alliance row, members | %d / %d | (same) | kept |
| D-076 | Alliance row, state: player has a request in | Asked | Requested | rewritten |
| D-077 | Alliance row, state: no room | Full | (same) | kept |
| D-078 | Alliance row, state: open | Anyone | Open | rewritten |
| D-079 | Alliance row, state: request only | By asking | Request only | rewritten |
| D-080 | Button under a roster row | Promote | (same) | kept |
| D-081 | Button under a roster row | Demote | (same) | kept |
| D-082 | Button under an officer's roster row (leader) | Pass the lead | Make leader | rewritten |
| D-083 | Button under a roster row | Put out | Kick | rewritten |
| D-084 | Roster and join request rows, Command Center level | CC %d | (same) | kept |
| D-085 | Join request row, button | Refuse | Decline | rewritten |
| D-086 | Join request row, button | Accept | (same) | kept |
| D-087 | Panel title | Alliance | (same) | kept |
| D-088 | Main button as built, before the first render | Join | (same) | kept |
| D-089 | Left side, own alliance, button | Leave | (same) | kept |
| D-090 | Viewed alliance, button in the tabs' place | Back | (same) | kept |
| D-091 | Find tab, search field placeholder | Name of an alliance | Alliance name | rewritten |
| D-092 | Find tab, search button | Search | (same) | kept |
| D-093 | Confirmation, canceling button as built, before D-059 sets it | No | Cancel | rewritten |

## E. Alliance chat and unit donations

`chat_page.gd`, `gift_sheet.gd`, `request_card.gd`. 20 rewritten, 15 kept, 0 new.

| ID | Where it shows | Before | After | |
|---|---|---|---|---|
| E-001 | Chat tab before the chat has opened: alone in the middle with no messages, or in the small note over the field when older messages are shown | Coming into the room | Joining chat... | rewritten |
| E-002 | Chat tab, chat open, no messages | Nobody has said anything yet | No messages yet | rewritten |
| E-003 | Placeholder in the empty message field | Say something | Message | rewritten |
| E-004 | Button between the field and Send, at rest: asks the alliance for units | Request | (same) | kept |
| E-005 | The same button, disabled, while the request is being sent | Asking | Sending... | rewritten |
| E-006 | Separator: joins a two-line no-connection message into one line for the small note over the field | ". " (replaces \n) | (same) | kept |
| E-007 | Fallback passed to OnlineText.reason for a message that can't be sent as typed | "" (empty) | (same) | kept |
| E-008 | Character count over the field, in the last 40 characters | %d / %d | (same) | kept |
| E-009 | Time left on an open request card | %s left (built as Format.duration(...) + " left") | (same) | kept |
| E-010 | Request card, in the button's place, once you have donated to it | You gave | Donated | rewritten |
| E-011 | Request card that is over because all the housing was donated | Filled | (same) | kept |
| E-012 | Request card that is over for any other reason: time ran out, a newer request replaced it, or the member left | Closed | (same) | kept |
| E-013 | Under your failed message when the server gave no known reason (fallback argument to OnlineText.reason) | It was not said | Not sent | rewritten |
| E-014 | Button on your failed message: throws it away | Remove | Delete | rewritten |
| E-015 | Button on your failed message: sends it again | Send again | Retry | rewritten |
| E-016 | Button under the no-connection message in an empty chat | Retry | (same) | kept |
| E-017 | Chip at the bottom right when you have scrolled up and new messages came; jumps down to them | New lines | New messages | rewritten |
| E-018 | Button beside the message field | Send | (same) | kept |
| E-019 | Donation sheet, in place of the unit cards, when none of your units are home (none trained, or all out) | You have no units to give | No units to donate | rewritten |
| E-020 | Donation sheet, closes it | Cancel | (same) | kept |
| E-021 | Donation sheet, the main button when it is built | Give | Donate | rewritten |
| E-022 | Donation sheet title, with the member's name | Units for %s | Donate to %s | rewritten |
| E-023 | Under each unit's picture: how many chosen of how many you have | %d / %d | (same) | kept |
| E-024 | Donation sheet, first sum: housing of the chosen units / housing the request still needs; turns yellow when full | %d / %d housing of room left | Housing needed %d / %d | rewritten |
| E-025 | Donation sheet, second sum: housing of the chosen units / most you can donate to one request (25); turns yellow at the limit | %d / %d housing in one gift | Donation limit %d / %d | rewritten |
| E-026 | Donation sheet, main button while the donation is being sent (disabled) | Giving | Donating... | rewritten |
| E-027 | Donation sheet, main button at rest | Give | Donate | rewritten |
| E-028 | Under each unit's name on the sheet: housing one unit takes | Housing %d | (same) | kept |
| E-029 | Stepper: one fewer of this unit | - | (same) | kept |
| E-030 | Stepper: one more of this unit | + | (same) | kept |
| E-031 | Button on another member's open request card; opens the donation sheet | Give | Donate | rewritten |
| E-032 | On the request card's meter: housing donated / housing requested | %d / %d | (same) | kept |
| E-033 | Toast when you press Send with 100 of your messages still unsent; what you typed stays in the field | Too many lines wait to be sent | Too many unsent messages | rewritten |
| E-034 | Note over the field when you press Request within 30 minutes of your last one; counts down | You can ask again in %s | Next request in %s | rewritten |
| E-035 | Note over the field when a donation whose answer was lost turns out to have gone through and the sheet closes | Your units are given | Units donated | rewritten |

## F. Simulated players

The names, alliance names, descriptions and chat messages of the simulated players the fake server shows. `src/net/host/simulated_*.gd`. 69 rewritten, 17 kept, 10 new.

| ID | Where it shows | Before | After | |
|---|---|---|---|---|
| F-001 | Player name, first part (targets, battle log, league, roster, chat) | Ash | Big | rewritten |
| F-002 | Player name, first part (targets, battle log, league, roster, chat) | Bolt | Cosmic | rewritten |
| F-003 | Player name, first part (targets, battle log, league, roster, chat) | Cinder | The | rewritten |
| F-004 | Player name, first part (targets, battle log, league, roster, chat) | Dax | Dark | rewritten |
| F-005 | Player name, first part (targets, battle log, league, roster, chat) | Echo | Its | rewritten |
| F-006 | Player name, first part (targets, battle log, league, roster, chat) | Flint | Iron | rewritten |
| F-007 | Player name, first part (targets, battle log, league, roster, chat) | Gale | King | rewritten |
| F-008 | Player name, first part (targets, battle log, league, roster, chat) | Hex | Lazy | rewritten |
| F-009 | Player name, first part (targets, battle log, league, roster, chat) | Iris | Lil | rewritten |
| F-010 | Player name, first part (targets, battle log, league, roster, chat) | Jett | Mad | rewritten |
| F-011 | Player name, first part (targets, battle log, league, roster, chat) | Koda | Moon | rewritten |
| F-012 | Player name, first part (targets, battle log, league, roster, chat) | Lyra | Mr | rewritten |
| F-013 | Player name, first part (targets, battle log, league, roster, chat) | Moss | Red | rewritten |
| F-014 | Player name, first part (targets, battle log, league, roster, chat) | Nyx | Sir | rewritten |
| F-015 | Player name, first part (targets, battle log, league, roster, chat) | Orbit | Sneaky | rewritten |
| F-016 | Player name, first part (targets, battle log, league, roster, chat) | Pixel | Turbo | rewritten |
| F-017 | Player name, second part | Ace | Boss | rewritten |
| F-018 | Player name, second part | Byte | Dave | rewritten |
| F-019 | Player name, second part | Crow | goose | rewritten |
| F-020 | Player name, second part | Drift | Ghost | rewritten |
| F-021 | Player name, second part | Ember | Jake | rewritten |
| F-022 | Player name, second part | Fox | (same) | kept |
| F-023 | Player name, second part | Grit | Leo | rewritten |
| F-024 | Player name, second part | Hawk | Ninja | rewritten |
| F-025 | Player name, second part | Ion | Panda | rewritten |
| F-026 | Player name, second part | Jinx | Pilot | rewritten |
| F-027 | Player name, second part | Knox | Rex | rewritten |
| F-028 | Player name, second part | Lark | Tank | rewritten |
| F-029 | Player name, second part | Mako | toast | rewritten |
| F-030 | Player name, second part | Nova | Viper | rewritten |
| F-031 | Player name, second part | Onyx | wolf | rewritten |
| F-032 | Player name, second part | Pike | Zed | rewritten |
| F-033 | Alliance name, first word (search list, panel, cards) | Ash | Dark | rewritten |
| F-034 | Alliance name, first word (search list, panel, cards) | Blue | (same) | kept |
| F-035 | Alliance name, first word (search list, panel, cards) | Deep | Royal | rewritten |
| F-036 | Alliance name, first word (search list, panel, cards) | Far | Elite | rewritten |
| F-037 | Alliance name, first word (search list, panel, cards) | Gold | (same) | kept |
| F-038 | Alliance name, first word (search list, panel, cards) | Iron | (same) | kept |
| F-039 | Alliance name, first word (search list, panel, cards) | Lost | (same) | kept |
| F-040 | Alliance name, first word (search list, panel, cards) | Mad | (same) | kept |
| F-041 | Alliance name, first word (search list, panel, cards) | Nova | (same) | kept |
| F-042 | Alliance name, first word (search list, panel, cards) | Old | Space | rewritten |
| F-043 | Alliance name, first word (search list, panel, cards) | Red | (same) | kept |
| F-044 | Alliance name, first word (search list, panel, cards) | Star | (same) | kept |
| F-045 | Alliance name, second word | Axis | Rebels | rewritten |
| F-046 | Alliance name, second word | Bears | (same) | kept |
| F-047 | Alliance name, second word | Crew | (same) | kept |
| F-048 | Alliance name, second word | Dawn | Squad | rewritten |
| F-049 | Alliance name, second word | Foxes | (same) | kept |
| F-050 | Alliance name, second word | Guard | Rogues | rewritten |
| F-051 | Alliance name, second word | Kings | (same) | kept |
| F-052 | Alliance name, second word | Owls | Vipers | rewritten |
| F-053 | Alliance name, second word | Pack | Sharks | rewritten |
| F-054 | Alliance name, second word | Reach | Legion | rewritten |
| F-055 | Alliance name, second word | Union | United | rewritten |
| F-056 | Alliance name, second word | Wolves | (same) | kept |
| F-057 | Alliance description (alliance panel, left column) | Everybody helps everybody. | active every day, donate when you can | rewritten |
| F-058 | Alliance description (alliance panel, left column) | Raid daily, donate often. | new players welcome :) | rewritten |
| F-059 | Alliance description (alliance panel, left column) | Quiet, friendly, no drama. | chill alliance, no drama | rewritten |
| F-060 | Alliance description (alliance panel, left column) | Officers answer requests. | Small crew, actives only | rewritten |
| F-061 | Alliance name when no two-word name is free | 001, 002, ... | (same) | kept |
| F-062 | A bot's chat message | Hello everybody | hey everyone | rewritten |
| F-063 | A bot's chat message | Slow and steady | need more metal | rewritten |
| F-064 | A bot's chat message | Walls first, always | ugh, walls again | rewritten |
| F-065 | A bot's chat message | Drones never sleep | no free drones again | rewritten |
| F-066 | A bot's chat message | One more upgrade... | one more upgrade and im done | rewritten |
| F-067 | A bot's chat message | Crystal is never enough | always out of crystal | rewritten |
| F-068 | A bot's chat message | Shields up | should be working lol | rewritten |
| F-069 | A bot's chat message | Quiet out there today | so quiet today | rewritten |
| F-070 | A bot's chat message | The view from orbit is great | phone about to die | rewritten |
| F-071 | A bot's chat message | Back in a bit | brb | rewritten |
| F-072 | A bot's chat message | Patience wins | wish upgrades were faster | rewritten |
| F-073 | A bot's chat message | I like the purple planets best | upgrading flak next, hate Gunships | rewritten |
| F-074 | A bot's chat message | Turrets in the middle, that is my rule | Turrets in the middle, trust me | rewritten |
| F-075 | A bot's chat message | Good luck out there | pushing league today | rewritten |
| F-076 | A bot's chat message | More drones, more fun | antimatter takes forever | rewritten |
| F-077 | A bot's chat message | Long live the harvesters | silos are full again | rewritten |
| F-078 | A bot's chat message | Never skip the Radar | Titans are so good | rewritten |
| F-079 | A bot's chat message | Off for now, see you all | gtg, later all | rewritten |
| F-080 | A bot's chat message | Small base, big plans | my base is such a mess | rewritten |
| F-081 | A bot's chat message | Morning, crew | hi | rewritten |
| F-082 | A bot's chat message | Ice worlds are pretty | ice planets look cool | rewritten |
| F-083 | A bot's chat message | Slept through my timers again | logged in and forgot to start an upgrade | rewritten |
| F-084 | A bot's chat message | Nice emblem we have | raiding eats so much shield time | rewritten |
| F-085 | The player's own name, given by the server on first sign-in (league, roster, chat, others' battle logs) | Colonist%04d | (same) | kept |
| F-086 | Building name (Build menu, info panel, chat's hint) | Alliance Beacon | (same) | kept |
| F-087 | A bot's chat message | (new line) | trying a new base layout | new |
| F-088 | A bot's chat message | (new line) | lab is always busy | new |
| F-089 | A bot's chat message | (new line) | finally got time to play | new |
| F-090 | A bot's chat message | (new line) | wifi is awful today | new |
| F-091 | A bot's chat message | (new line) | EMP Burst is underrated | new |
| F-092 | A bot's chat message | (new line) | too much to upgrade | new |
| F-093 | A bot's chat message | (new line) | Hover Tanks are so slow to train | new |
| F-094 | A bot's chat message | (new line) | need a bigger Hangar | new |
| F-095 | A bot's chat message | (new line) | Breachers just melt walls | new |
| F-096 | A bot's chat message | (new line) | back | new |

## Other changes that came with the wording

- **A player's league is shown by name** on the system map's label and the target sheet, in place of "Tier 3".
- **The leave and kick dialogs depend on the alliance's join type**: an open alliance can be rejoined later, and
  a request-only one needs a new request. The dialog closes if the type changes while it is open.
- **A missing replay says "Replay unavailable"**, and an attack the server has no record of says "Something went
  wrong". Both share an error code with a missing player, which would have said "Player not found".
- **A sync that stops because the server has no online rules** has its own line, "Online play unavailable".
- **A donation's chat line names the units before the receiver**: "LazyPanda donated 3 Rangers and a Titan to you".
- **Boxes resized for the new text**: the alliance list's state column (120) and the form's two join types (185
  each); Accept (150) and Kick (135) for their "...ing..." forms; the Request button (172) for "Sending..."; the
  donation sheet's Donate button (228) for "Donating..."; the "New messages" chip, in 20 px type beside the list
  so that it covers no other member's message; the deploy card's "ALLIED" tag, moved into the gap before its
  card; a player's league name on the target sheet's strip, from a 150 px minimap (an outpost's band keeps 130).
- **The simulated chat has 33 messages**, up from 23, so they repeat less often.
- **The harness scenarios' sample text** (the alliances they create, the messages they type) was rewritten the
  same way, because it appears in the screenshots a review looks at. Text that only measures something stayed.

## Not changed

- "Housing needed 0 / 12" with nothing chosen can read for a moment as "none needed".
- The "New messages" chip can cover the end of the player's own long message, as it could before.
- "Still confirming your last attack" wraps onto two lines on the donation sheet.
- The scenarios' hand-written players keep their names (NyxHawk, MossByte, KodaAce).
- Comments and the reference docs describe the screens in their own words; only their quotes of on-screen text
  were changed.
