# WoW TCG Duel

A private Ruby simulator with a browser board and terminal client. Both clients offer all nine Heroes of Azeroth class starters. Each contains its hero and the original 32 main-deck cards. Decklists are transcribed from the [physical starter inventories](https://junk.alanv.org/?paged=3&tag=wow) and [Warrior and Warlock inventories](https://junk.alanv.org/?paged=2&tag=wow).

## Heroes of Azeroth collection

Use **Set checklist** to browse all 361 numbered English front scans. Search by collector number or name, then use **View** for a larger image. During play, selecting a visible card opens its actions and an **Enlarge card** button. Opposing hand cards and face-down resources have a common back and public counts. Hero face and flip status appear in the board text.

The included CSV lists collector number, name, rules availability, starter-test coverage and scan path. A playable flag means the engine accepts the card. Starter integration checks confirm deck construction and complete bot matches; individual powers can need further interaction tests. The English JPEG scans are 312 × 440 pixels, from https://wowcards.info/scans/azeroth/en/ (numbered 1.jpg through 361.jpg). The checklist uses the supplied Official Card Reference. The local copy works offline.

To import replacement JPEG scans, put numbered files such as `008.jpg` or `Azeroth-8.jpeg` in a folder and run:

```sh
ruby azeroth.rb import path/to/folder
ruby azeroth.rb checklist > Heroes-of-Azeroth.csv
```

## Open the graphical table

With Ruby 3.3 or newer, open a terminal in this folder and run:

```sh
ruby web.rb
```

Open the **Host** link printed in the terminal. For bot practice, select both decks and start. Click a card to inspect it or choose a legal action from the decision panel. After choosing an attack or ability, select its target on the board or from the action buttons. The chain shows pending effects; pass priority to let them resolve. The browser needs no installation or external assets.

### Host multiplayer

On Windows, double-click **Host Multiplayer.bat** in this folder. On any supported platform, run:

```sh
ruby web.rb --multiplayer
```

The launcher starts the Ruby server and the installed `cloudflared` executable, then opens the host lobby in your browser. If the browser does not open, use the Host link in the terminal. Once the tunnel has an address, click **Copy friend invite** and send it privately. Your friend opens it in a browser. Each of you picks a deck and clicks **Ready**, then the host clicks **Start duel**. Changing decks clears that seat's ready status. Use **Rematch** after a finished game to keep the room and deck choices.

Keep the host terminal open during play. Refreshing a tab reconnects to its seat. Stopping the launcher ends the room and its tunnel. Starting again creates a new invite. If you already launched `ruby web.rb`, choose **Friend with a seat link → Host multiplayer online**. If you use your own SSH tunnel, both players can instead use their respective printed seat links through the forwarded local port.

## Play against the bot in the terminal

Install Ruby 3.3 or newer. Unzip the project, open a terminal in the directory containing `play.rb`, and run:

```sh
ruby play.rb bot
```

Enter the number next to a move. P1 and P2 are the seats; H1 and H2 are their heroes. Each ally and equipment gets its own ID. The board shows remaining health after damage. Attackers choose a defender, and an eligible Protector can redirect the attack. Passing yields priority. Two consecutive passes resolve the top link or advance the game when the chain is empty. The program passes automatically when passing is your only legal move. Ctrl-C closes the client.

The bot selects from the same legal moves as a human and sees the same information. It considers lethal damage, favorable trades, protection, equipment and its resource curve. It is a heuristic opponent.

## Play with a friend using the terminal

Each player needs Ruby and a copy of this folder. The host also needs a computer reachable through SSH. The game server listens only on loopback, and the SSH connection carries your friend's traffic. The application has no public lobby or matchmaking service.

1. On the host, start a match with `ruby play.rb host`. Keep that terminal open. It prints two seat keys.
2. In a second terminal on the host, run `ruby play.rb join` and enter the first key.
3. Give your friend the second key privately. On their computer, have them run the following command using their authorized SSH login on the host. Leave the tunnel open.

   ```sh
   ssh -N -L 4767:127.0.0.1:4767 friend@your-ssh-host
   ```

4. In a second terminal on their computer, they run `ruby play.rb join` and enter the second key. The server assigns seats by key. Both players receive the public board, chain, and graveyards. Each sees only their own hand and face-down resource identities.

The host process holds one match in memory. A player can reconnect with the same key while the host keeps running. Stopping the host ends the match. If port 4767 is busy on the friend's computer, change the first 4767 in the SSH command to 4768, then use `DUEL_PORT=4768 ruby play.rb join` on that computer.

## Build a deck

For terminal games, copy a starter such as `warrax.json` and change the card names and counts. The exact playable names, types, costs, printings, and ally statistics are in `cards.json`. Use at least 60 cards and up to four of each name. The hero starts in play and is separate from that count.

```sh
ruby play.rb bot my-deck.json tazo.json
ruby play.rb host my-deck.json friends-deck.json
```

The host selects both deck files before hosting. Both decks can be different or identical. The game rejects unknown cards, invalid copy counts and undersized decks.

## Browser deck editor

Open **Deck Editor** in the lobby. Choose a hero and build a deck, or open a starter as a template. Search by name, collector number or printed attributes. Combine terms such as `orc warrior common` or `hunter ranged bow`. The type, cost, faction, set and hero-compatibility filters also apply. Use the plus and minus controls to change quantities. Hover or focus a card to preview it, or select its image to open it at full size. The decklist supports picture and text views.

Open a starter or saved deck and choose **Duplicate deck** to save an independent copy. **Delete deck** removes your saved deck after confirmation. Exact official starter lists can be played at their printed size. Other decks use the 60-card Constructed minimum.

The editor checks the same Constructed rules used when the server loads a deck. The hero starts separately from the 60-card minimum. A card normally has a four-copy limit. Unlimited cards use their printed exception. The editor also checks faction, class and talent restrictions.

An unfinished draft stays in the browser. **Save deck** adds a legal deck to the host’s collection. Either seat can build a deck, and the host can select either saved deck under **Play**. Other seats see the saved deck’s name and hero. The host stores saved decks in `~/.wow-tcg/decks`. Set `DUEL_DECK_DIR` to choose a different folder.

## Rules coverage

Implemented for the included pool, against Comprehensive Rules v7.4 and the supplied Official Card Reference:

| Area | Behavior |
| --- | --- |
| Starting and ending a game | Random choice of who selects the starting player, seven-card hands, one mulligan each, first-player draw skip, fatal hero damage and decking |
| Turn and priority | Ready, draw, action, end and wrap-up; hand-size discard; last-in-first-out chain; explicit responses and target rechecks |
| Resources and quests | Once-per-turn placement, face-down cards, face-up quests, reward costs and drawing cards |
| Combat | Proposals, attack and defend windows, optional protection, exhaustion, simultaneous damage, persistent ally damage and fatal-damage removal |
| Keywords | Elusive, Ferocity, Protector, Stealth and Long-Range |
| Equipment | Optional attack and defense strikes, strike costs, slot conflicts, armor prevention and equipment destruction during combat |
| Card effects | Targeted damage, Heroic Throw's discard alternative, Anduin and Blaine hero powers, enter-play draw and two-target ATK triggers, and end-of-turn modifier expiry |

The complete supplied PDFs cover a much larger game. The engine currently handles the heroes in Duel::HERO_DATA and the supported cards listed in cards.json. The remaining cards, general triggered and replacement effects, attachments, locations, Master Heroes, raids, battlegrounds, Limited and side decks need additional implementation. The full reference is searchable, and only the entries in `cards.json` are legal in the simulator. Editing the catalog alone cannot implement a new kind of power.

## Look up a rule or card

Search the text extracted from either supplied PDF. Results include the PDF page number. Use a short phrase if the original wraps a sentence across lines.

```sh
ruby lookup.rb cards "Golem Skull Helm,"
ruby lookup.rb rules "602.2a"
```

## Run the checks

```sh
ruby test_duel.rb
ruby test_network.rb
ruby test_tinkers.rb
ruby test_azeroth.rb
```

The engine suite includes seeded bot duels and focused rules cases. The network test starts a real loopback host on an available port, plays a full match through two authenticated seats, and checks stale moves, wrong-seat moves and invalid keys.


## Set implementation coverage

The checklist marks all 361 Heroes of Azeroth printings playable. Each printing has a catalog entry and a card scan. Ta’zo now plays Fireball, Frostbolt and Counterspell. On the public board, attachments identify their host and eligible spells on the chain offer a Counter button. Ordered start-of-turn triggers resolve last-in, first-out.

For a custom terminal deck, copy a starter JSON file, set its hero and card counts, and run `ruby play.rb bot your-deck.json tazo.json`. Costs, faction and class restrictions are checked when loading decks. Ironforge Guards and Orgrimmar Grunts have the Unlimited tag. Run `ruby test_set_powers.rb` for the attachment, interruption, prevention and continuous-effect regressions.

Custom decks can now use Graccus (Paladin), Dizdemona (Warlock), or Grennan Stormspeaker (Shaman). For Chain Lightning, select targets in damage order. Graveyard choices distinguish individual copies of the same card.

To bring a WoW TCG Browser deck into the simulator, open it on the site, click **Print the deck**, and copy the printable list. Paste it into **Deck Editor → Import** or open a saved text file. The importer also reads named cards in Tabletop Simulator saved-object JSON. Review the supported card count and any missing cards or side-deck entries before choosing **Import supported cards**. The draft needs a supported hero, and the usual legality checks apply before saving it for play. **Export** produces a copyable or downloadable deck list in the site's printable format.

### Playtesting tools

In the host's Deck Editor, open a card’s full preview and choose **Test this card** to start solo practice. Practice chooses a compatible hero and prepares resources and targets. Searing Totem starts at its target choice. **Restart scenario** restores the opening position.

The chain shows targets in order. Hover or focus a link to inspect the source and highlight its targets. Chain Lightning marks its targets with their damage amounts. **Pause settings** lets each seat stop auto-pass for combat, the end phase, or an opposing chain link. Manual **Pass priority** continues play.

**Report issue** in the table log downloads a JSON snapshot of the current decision. Add the card name and what happened before downloading. The file includes that seat's legal moves and recent choices and may reveal cards from its hand.

## Preparing another set

The developer tool `set_intake.rb` builds an implementation queue from a local [Cardcarp WoW checkout](https://github.com/yeahben/cardcarp-wow). It uses the raw YAML files with Ruby's standard library. Run from `wow-duel`:

```sh
git clone https://github.com/yeahben/cardcarp-wow.git ../cardcarp-wow
ruby set_intake.rb ../cardcarp-wow standard/01-azeroth/02-through-the-dark-portal > dark-portal-review.json
ruby test_set_intake.rb
```

Each output entry represents one rules blueprint and lists its printings in the selected set. The original blueprint can come from an earlier release. Record the Cardcarp commit with your batch (`git -C ../cardcarp-wow rev-parse HEAD`) so another contributor can reproduce it.

Start with **review ally candidate** entries. Compare the suggested catalog record with the scan and official rulings, then add the approved entry to `cards.json` and exercise it in the simulator. For **compare existing implementation**, compare the full blueprint with the existing card before reusing its behavior. **Name collision** needs a distinct identity before either card can be enabled in the name-keyed engine. For **implement mechanics**, use the preserved paragraphs, symbols and stats to identify an existing effect or implement and test the missing rule. Review errata and restrictions separately. Generating the queue leaves the live catalog and deck legality unchanged.
