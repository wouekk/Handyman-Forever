# Handyman changelog

## 0.31.2 - 2027-01-01
- Players who give their services away, such as "FREE food, water and portals, whisper me", no longer pop up as customers or get invited, in chat or by whisper. Players who ask for a free portal still do.
- "Don't pay for summons" and "no gold needed" are no longer read as a request.

## 0.31.1 - 2027-01-01
Your offer text names all your services.

- With several professions the links to your recipe lists took most of the room, so the last services stood there without a single item, or fell out of the line. Now every service gets its turn before the links do.
- When the line is still too long, your skill numbers, "your mats" and the prices go first. A service only stays out when there is no room even for its name.
- Professions and camp stations still go in Trade, and portals, summons, food and lockpicking in Services where there is one. Those are two lines, because Blizzard wants them in their own channels.

## 0.31.0 - 2027-01-01
Camp stations: the Loom, the Arcane Salvager and the rest.

- New service, Camp stations: what your profession can put up at a campfire for everybody near it. All twelve of skill 300 are in: Alchemy Laboratory, Anarchist's Workbench, Arcane Forge, Fishing Hut, Iron Oven, Loom, Master Forge, Molten Foundry, Plague Doctor's Laboratory, Seed Hybridizer, Sewing Machine and Trapper's Workbench.
- So are the twelve before them, from a skill of 125 or 140: Anvil, Arcane Salvager, Cookie's Feast, Fermenter, Field Guide, Fishing Rack, Greenhouse, Repair Bot, Rock Garden, Spinning Wheel, Tanning Rack and Toxin Study.
- My services lists the ones of your professions, each with its own price and switch. They start switched off. One your skill is too low for says what it needs.
- On the market you can request a station, one at a time, and search by its name or its profession.
- "LF loom" or "need an arcane salvager" in chat and whispers counts as a customer, if you offer that one. Players who only sell or buy the blueprint don't.
- The button on the job places the station from your bags, or tells you when you have none.
- Camp stations have their own pin on the map. Restart the game after this update, or the map pins look wrong.
- Players with an older version of Handyman don't see camp stations. Everything else works with them as before.

## 0.30.0 - 2026-12-30
Your customer on the map.

- A customer in your party gets their own pin on the world map and the minimap. It moves with them and goes away when the job is done or they leave. They don't need Handyman. OpenMap works too.
- The pin wears their badge: bronze, silver, gold or purple for Certified Handyman badges, and the coin for Patrons. Without a badge it is plain gold with a hammer.
- When they are further away than the minimap shows, the pin stands at its edge and points the way.
- Move the mouse over the pin to see who it is, what they want and the zone they are in. A click opens the job.
- Settings has a new part, Map pins. Pin size makes all of Handyman's pins smaller or bigger, from 50% to 250%, for every screen. The customer pins have their own switch.
- The game doesn't tell where players are inside dungeons and raids, so there is no pin there.

## 0.29.0 - 2026-12-30
Patron badges for players who tip well.

- Tip 5g or more within 24 hours and you are a Patron for 24 hours. Tip 10g or more and you are a Gilded Patron for 7 days. A tip is what you pay on top of the price in a completed trade, or all of it when the player works for tips. Only services you asked for through Handyman count.
- The gold badge stands beside your name on the market, on requests, in the customer list, on whisper tabs and at the top of your own window. Other Handyman users see it while you are on the live market.
- It is for looks only. It changes no order, no price and nothing you can do.
- Small gold stars twinkle around it. Settings, under Look, has a switch for them: Show Patron sparkles.
- Badges no longer have tooltips.
- /handy test shows made-up Patrons. /handy test patron 1 and /handy test patron 2 show the badges on you, on your screen only.

## 0.28.0 - 2026-12-30
Badges instead of stars, and a fairer market.

- Four Certified Handyman badges for players who do services: Verified, Trusted, Certified and Master Artisan. They come from your trades, how many different customers you had, and their votes. The tooltip shows the numbers behind a badge, and History shows your own badge and what the next one takes.
- Stars are gone. After a trade you give a thumb up or down, one a day for the same player. You can change it or take it back in History. Earlier ratings count too: 4 and 5 stars as a thumb up, 1 and 2 as a thumb down.
- The setting to opt out of ratings is gone. On the live market, other Handyman users see how many trades, customers and votes you have.
- An offer far below what others asked in the last seven days is marked "unusually low" and doesn't get a top spot. It isn't blocked, and Go lower no longer follows it.
- One very cheap item no longer lifts a player's whole list to the top. With a service picked, all of a player's prices for it count. With no service picked, players in your zone come first, then badges.
- Buyers now see the lowest price for food and water, 1g for 3 stacks, on the offer, when asking and when requesting.

## 0.27.0 - 2026-12-30
- New switch in Settings, under Finding customers: Invite new customers by itself. When Handyman finds a customer in chat or by whisper while you are open, it invites them to your group at once. It starts off.
- Each request gets one invite, and the same player at most one in ten minutes. Nobody is invited while you are in combat, in an instance, in a raid or away, when your party is full, or when somebody else leads it.
- A customer who accepts becomes your job by itself, so their payment is counted. Customers from the live market still wait for your Reply, because that settles the price.

## 0.26.0 - 2026-12-28
- The popup for a customer who wants food or water has the Invite button too, as for portals and summons.

## 0.25.1 - 2026-12-28
- Short requests for food and water, such as "wtb water 55" or "need food pls", are now found in chat. So are requests that link a conjured item.

## 0.25.0 - 2026-12-28
- Sellers who write "Say WTB PORT and you're invited" are no longer taken for customers.
- The popup for a new customer has an Ignore button for long messages. That message, and ones much like it, won't come up again, whoever posts them. In the customer list, Shift-click the x does the same.
- Handyman saves the text of an ignored message without the name of the player who wrote it. Settings lists them under Ignored messages, and a click brings one back.
- Short messages such as "WTB port" can't be ignored, so you don't miss real customers.

## 0.24.0 - 2026-12-28
- The popup for a new customer who wants a portal or a summon has an Invite button. One click takes the job, opens their tab in the whisper window and invites them.

## 0.23.0 - 2026-12-28
Serve a customer from the whisper window.

- While the whisper window is open, it has the job of the customer in that tab: price, Invite, Cast with the portal menu, Trade, Done and Drop. The separate job card comes back when you close the window.
- A finished trade shows there too, and Done turns gold.
- When a customer has no open job left, a button takes you to the next one.
- In combat the game doesn't let addons move cast buttons, so the job leaves the window and comes back after the fight. Whispers go on.
- Settings has a switch for it: Job in the whisper window.

## 0.22.0 - 2026-12-28
- A Thank you button in the whisper window, and on the popup after a trade. One click whispers your customer: "Thank you for using my services, good luck, have fun!"

## 0.21.1 - 2026-12-28
- When a trade with a customer goes through, a popup says so at once, with what they paid. Click Done to put the job in History, or Not yet to keep it.
- Closing the job bar no longer hides your next customers too. Before, it stayed away until you reloaded.

## 0.21.0 - 2026-12-28
- Every offer you post starts with the tag [Handyman]. Players who have Handyman see the tag in gold in Trade and Services, for your offers and everybody else's. The game doesn't let anyone send colours, so other players see it in the normal chat colour.

## 0.20.0 - 2026-12-28
A portal menu, a clear Invite button, and an offer text that keeps up. It works together with older versions.

- Cast portal now unfolds a small menu with your faction's cities. Click one to cast its portal. The city your customer asked for is marked, and portals you haven't learned are greyed out.
- The whisper window has a clear Invite button, and so does every customer on the Post offer page.
- Your offer text changes by itself when you pick other services, recipes, prices or a meeting place, also when you added words of your own around it, and also while the Edit text window is open.
- If you rewrote the list of services yourself, Handyman writes a new text at your next pick and keeps yours. Edit text has a button to bring it back.

## 0.19.1 - 2026-12-27
Smoother play. It works together with older versions.

- Many chat lines or market messages at once, such as after joining a channel, no longer cause a hitch. They are read a few at a time.
- Finding out which recipe a chat line means takes less work, also for characters with many recipes.
- The map marks around the minimap rest while you stand still, and a very full market is drawn less often.

## 0.19.0 - 2026-12-27
Food and water are sold as a number of stacks for a price. It works together with older versions.

- My services has two fields for conjured food and water: how many stacks, and what they cost together, such as 3 stacks for 1g.
- The market, the map and your posted offer show it the same way. Customers choose how many times they want it.
- The lowest price stays 1g for 3 stacks. More is up to you. A price that is too low moves up to the limit.
- A price you set in 0.18.0 stays, as the price for 1 stack.

## 0.18.0 - 2026-12-27
Meeting points and a map. It works together with older versions. New files came in, so restart the game once after updating.

On the map
- Players who offer something show as pins on the world map and the minimap, with an icon for their service. It works on the game's own map and in OpenMap.
- A card under the mouse says who it is, what they offer, the price and where they meet. A click opens their offers.
- Somebody you have an order with lights up.
- You are only on the map while you are open for work and on the live market. Settings has a switch for it, and others to hide the pins.

Where you meet
- On Post offer you choose where customers find you: where you are, the spot you stand on, or your map pin.
- "I come to you" lets customers ask you to come to them, for a price you set. They have to wait in an inn or a city.
- A pin button marks the meeting place on your map.

Market
- A button shows only players in your zone or city. The icons say how many offer that service near you.
- Food and water are sold by the stack, and you choose how many stacks you want.
- Conjured food and water cost at least 33s 34c a stack, which is 3 stacks for 1g. Lower offers and bids are not possible.

Names
- Names in Chinese, Korean and Cyrillic letters show properly.

## 0.17.0 - 2026-12-27
Improvements picked from the list. It works together with older versions.

Jobs
- With several jobs open, a button on the job bar goes to the next customer. The hammer in the customer list shows that customer's job.
- The job bar fades during a fight and is clear again under your mouse.
- When nothing happened with a job for an hour, Handyman asks if you want to close it. A paid job goes to History.
- The last whispers with customers of open jobs are still there after a /reload.
- History shows which of your characters did a job.

Market
- When a request you bid on ends without you, Handyman tells you.

Windows
- Hidden players can be shown again one by one.
- The search fields have a button to empty them.
- "Window background" is grayed out while EllesmereUI's Custom Color paints the background.

Chat
- Public chat is read in English only. The words of other languages from 0.16.0 are out again.

## 0.16.0 - 2026-12-27
A big round of fixes after a check of the whole addon. It works together with older versions.

Market
- Picking a bid keeps your request until the player answers. If nobody answers within five minutes, or they say no, it opens again.
- You can ask one player for two services at the same time, and cancelling a request now tells the other player.
- A paid job always ends up in History, also when it was cancelled or forgotten.
- When a price went up since you clicked, Handyman tells you.
- Customers who wait for your answer are still there after a /reload.
- Large offers arrive complete. When yours has more than fits on the market, Handyman tells you.
- Joining is more patient when the game is slow, and the board is much quicker with many players.

Jobs and whispers
- Buttons on the job bar always act on the job you see.
- A job starts only when your whisper really went out. When the player is offline, the whisper window says so and gives you your text back.
- Late payments, change and a second service for the same player are counted right.
- Popups go away when the request is gone, wait until a fight is over, and come at most once a minute per player.

Chat
- Understands numbers and short forms like "15 agi gloves", "9 str bracer" and "LF ench".
- Knows better who asks and who sells, and no longer takes everyday whispers for customers.
- Recipe links of every profession are recognised, and three weapon enchants were added.

Windows
- Lists keep still under your mouse, so you click what you aimed at.
- A price or text you were writing stays with the service it belongs to. An empty price goes back to the price of the whole service.
- Search finds numbers and words like "enchanter", and long names no longer run into prices.
- Test mode leaves nothing behind.

## 0.15.1 - 2026-12-27
- The windows follow EllesmereUI's Custom Color background. It goes before the theme; without it nothing changes.

## 0.15.0 - 2026-12-27
- Pick a theme in Settings, under Look: Brown, Gray, Black or Blue. It changes at once. Brown is the default, the same look as before.
- Logos, gold for money and EllesmereUI's accent colour are the same in every theme.
- With a white or very light accent, the knob of a switch no longer disappears.

## 0.14.1 - 2026-12-25
- Fixed: outside a city, posting did nothing and still started the three-minute wait. Trade and Services only work in capital cities, and Handyman now says so on the button, in the channel menu and on `/handy post`. It changes by itself when you enter a city.

## 0.14.0 - 2026-12-25
- My services has a refresh button that reads your recipes again. It opens the profession for a moment. Your switches and prices stay.
- A recipe you learn shows up in My services right away, without opening the profession.
- My services now says "8 offered" instead of "8 on".

## 0.13.0 - 2026-12-25
- Offers on the Market page now show one row per player, for example "You: 3 services". Click a player to unfold everything they offer, with prices and Ask.
- "Show more" makes the window taller when the list doesn't fit, as far as your screen goes. "Show less" brings it back.
- A search or a service icon shows the matching service and its price on the player's row. A search with several matches lists them right away.

## 0.12.1 - 2026-12-25
- Buttons, messages and settings now say "offer" and "post" instead of "advert" and "advertise". `/handy post` posts your offer; `/handy ad` still works.

## 0.12.0 - 2026-12-25
- Handyman never writes a whisper for you any more. Reply opens an empty whisper, you write it, and the job starts once you send it. Whisper on the Market page works the same way. The offer you post is the only text Handyman writes.
- "My own reply" and "Invite when I reply" are gone from Settings. Invite players with the button in the whisper window or on the job bar.
- When a whisper doesn't say which service it is about, Handyman says so and no longer guesses.
- Popups ignore clicks for a moment after they appear, so you can't press one by accident.
- The whisper window keeps what you wrote for each player apart.

## 0.11.2 - 2026-12-25
- The Customers page is now called Post offer. The players who whisper you or ask in chat are still listed on it, under Customers.

## 0.11.1 - 2026-12-25
- Fixed: Edit text opened an empty box. It now opens with the advert in it. The boxes in Report a problem had the same fault.

## 0.11.0 - 2026-12-25
- Request a service has a switch for "I have the materials", for enchanting and the other crafts. It starts on and remembers your last choice. Players who can do it see it on your request.
- Clearer menu names: Work is now Customers, and Services is now My services.

## 0.10.0 - 2026-12-25
- One switch for a whole profession or your class, on the Services page. Your recipe switches and prices stay for when you turn it back on.
- Edit text, next to the advert: change it before you post it, with its own text for Trade and for Services. Handyman tells you when your prices or services changed since you wrote it.
- The Market page always shows Request a service and Offer a service. Jobs are now called requests.
- A request can have up to six things of one service, such as two enchants or several portals. Players bid one price for all of it.

## 0.9.1 - 2026-12-25
- New code for placing the minimap button and for reading player names. Nothing works differently for you.

## 0.9.0 - 2026-12-25
- Report a problem: a bug button at the top of the window, in Settings, and `/handy report`. Write what went wrong; Handyman adds versions, settings and recent errors, and gives you a filled-in GitHub report or plain text to copy. No player names are added.
- Handyman tells you once when something goes wrong inside it.

## 0.8.1 - 2026-12-25
- Only Handyman users can be rated. Customers without the addon get no stars and no rating window.

## 0.8.0 - 2026-12-25
- The live market starts off. The Market page says what is shared and has a button to join. Everything else works without it, sellers seen in chat too.
- Invite when I reply starts off. New invite buttons on the job bar and in the whisper window.
- Stars only after a completed trade with that player.
- New setting: Let others rate me. When it is off, other Handyman users drop your stars and can't give new ones.
- Settings you already have stay as they are.

## 0.7.0 - 2026-12-25
- Services and channels for the advert are dropdown menus with ticks. Tick as many as you like.
- With more than one channel, each click posts in the next one.
- Adverts only go to Trade, and to the services channel where there is one, because Blizzard's advertising rules allow no other. Portals and other class services go to the services channel when you are in it.

## 0.6.0 - 2026-12-25
- New for mages: Portal with pickup. You travel to the customer with a Scroll of Liminal Passage, then open their portal. Own switch and price in the class section.
- The class section also lists what your class can learn but you have not yet, greyed out.
- The job bar takes you through it: Go to them, then Open portal. It says what is missing (scroll, party, resting).
- The portal is picked from what the customer writes; the arrows on the job bar change it.

## 0.5.0 - 2026-12-25
- Offers go by recipe. Services lists what each profession can make, each with its own switch and price. Only top enchants start switched on.
- Top enchants you don't have yet are listed greyed out. Stat enchants show the stat: INT, ALL STATS, SP.
- Your class has its own section: portals, food and water, summons, lockpicking.
- The advert names what is switched on.
- Market: search a recipe, see everything one player offers, and post a job for one recipe. Players who already sell it show up at their list price next to the bids.
- A whisper window with a tab for each customer. It can be switched off.
- Popups are always on top.
- The small advert bar can be closed. Show it again from Work, Settings or /handy bar.
- Everybody needs 0.5.0 to see each other on the market.

## 0.4.0 - 2026-12-25
- New Market page, live between all Handyman users: who offers what right now, for how much, with zone and stars. Cheapest first. Go lower puts your price just under the cheapest other one.
- Players who sell a service in public chat are listed too, marked as seen in chat.
- Post a job: say what you need and the most you pay. Providers bid lower and lower, everybody sees the lowest bid, and you pick one.
- A popup when somebody bids under you, with one button to go lower.
- Stars for both sides after a job, one to five, no comments. Change or take them back any time in History.
- Earnings is now History and also lists services you paid for.
- New settings: join the live market, job popups, show my zone.
- /handy test now fills the market with made-up players who bid and answer.

## 0.3.0 - 2026-12-25
- New look for every window: warm dark metal with bronze lines and gold corners, Inter type, own art and icons. It sits beside EllesmereUI and Polestar, and follows EllesmereUI's accent colour live.
- The main window has a side column and four pages: Work, Services, Earnings and Settings.
- Work opens with one card that says what to do next, with one gold button.
- An open or closed switch and today's gold are always in view.
- Earnings shows the last seven days.
- New settings: window size, and EllesmereUI's font.
- The popup, job bar and advert bar are redrawn to match.

## 0.2.0
Now only about offering your own services. New: advert line with details, prices and a clickable recipe list, channel picker, small advert bar, customers from whispers, own reply text, Add my target. Removed: finding providers, search, open requests, offers and the hidden channel.

## 0.1.0
First beta: Find, Work, Log and Settings tabs, 12 services, recipe search, open requests, job bar, chat reader.
