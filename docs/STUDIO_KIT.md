# BrainQuest Studio Kit status

| Must-have | Status in this build | Where |
|---|---|---|
| Review prompt | ✅ Own pre-prompt (5 stars): 4-5 → Google Play review, 1-3 → feedback email. Asked after the **3rd win** with ≥2 stars, then every 5 wins, never after a loss, shown **instead of** the full-screen ad that time | `Studio.should_ask_review`, `Main.show_review_prompt` |
| Ads | ✅ **Real AdMob** on Android (Poing Studios plugin 5.1, Google Mobile Ads next-gen SDK): GDPR consent (UMP) → banner (anchored adaptive, menus only), interstitial (natural breaks, pacing + guardrails: gap ≥60 s, ≤40/day, grace levels, payers/VIP ad-free), rewarded (x2 coins, +1 hint, undo-after-fail, free coins, x2 login reward), app open (after 4 h away). Preloading with retry back-off, ad-revenue milestone events `ad_rev_01/02/05/10`, "Privacy choices" in Settings. ⏳ Uses Google **test ad units** until the real IDs are pasted into `REAL_UNITS` in `scripts/studio/AdMobAds.gd` and the app ID into `project.godot` → `[admob] general/android/app_id`. Debug builds always use test units. Editor/desktop shows labelled simulated ads | `Studio.gd`, `scripts/studio/AdMobAds.gd` |
| In-app purchases | ✅ VIP No-Ads (`remove_ads`), Gem Pack (`gems_pack`), Coin Chest (`coin_chest`), payer flag. ⏳ **Test purchase** screen until Play Billing plugin is added | `Studio.purchase`, `ShopScreen.gd` |
| Firebase A/B testing | ✅ Live Ops `abKeys` step implemented; `Studio.set_remote_config()` feeds REMOTE-source values in. ⏳ Needs the Firebase plugin | `LiveOps.resolve`, `Studio.firebase_remote_value` |
| Daily challenge + rewards | ✅ Daily Patrol Challenge (5-case rotation), streak bonuses at 3/7/14/30 days, 7-day login calendar with x2-by-video | `GameManager.gd`, `HomeScreen.gd` |
| Snug Live Ops | ✅ Client + resolver + cache + 5 s timeout + kill switch, maintenance / update / announcement messages, build stamp in Settings. ⏳ Game card must be added to the dashboard (below) | `LiveOps.gd` |

## Plugin hook-up (next step)
Search for `PLUGIN:` in `autoload/Studio.gd` and `scripts/Main.gd`. Each marks the one place to call the plugin.
Planned plugins (all need `gradle_build/use_gradle_build=true` in `export_presets.cfg` and the Android build template):
- ✅ AdMob: Poing Studios Godot AdMob plugin 5.1 (installed in `addons/admob`, Android binaries committed). Unity Ads mediation: set `admob/mediation/unity_ads=true` in project.godot once the Unity placements exist.
- Play Billing: GodotGooglePlayBilling
- In-app review: a Godot Play In-App Review plugin
- Firebase Analytics + Remote Config: a Godot Firebase Android plugin

## Live Ops dashboard entry (`snug-liveops` → `src/lib/blueprint/games.ts`)
```ts
{
  id: "brainquest",
  name: "BrainQuest: Patrol & Riddles",
  family: "A",
  packageName: "com.snugpuzzle.brainquest",
  status: "built",
  tagline: "Cops & robbers logic riddles",
  color: "#4FC3F7",
  repo: "RaviSanchala01/BrainQuest",
  connected: ["liveops.*", "maintenance.*", "update.*", "announce.*", "ads.interstitial.*", "ads.graceLevels",
    "ads.payersNoInterstitials", "ads.rewardedResetsTimer", "ads.rewarded.*", "ads.banner.*", "ads.appOpen.*",
    "economy.coinsPerWin", "economy.coinsPerStar", "economy.videoCoins", "shop.removeAdsProductId",
    "shop.notEnoughCoinsOpensShop", "features.dailyChallenge", "features.loginCalendar", "daily.reward",
    "streak.rewards", "login.rewards", "rewards.doubleWithVideo", "rating.*", "puzzle.hintPrice", "puzzle.parSlack",
    "brainquest.hintBundlePrice", "brainquest.continueWithVideo"],
  defaults: { "rating.firstLevel": 3, "rating.every": 5, "ads.interstitial.startLevel": 4, "ads.graceLevels": 3,
    "ads.banner.startLevel": 5, "ads.appOpen.startLevel": 6 },
  extras: [{ id: "brainquest", title: "BrainQuest", description: "Hints and continues",
    params: [
      p("brainquest.hintBundlePrice", "Hint bundle x5 price (coins)", "int", 200, "P1", ["purchases", "ads"], { min: 50, max: 1000 }),
      p("brainquest.continueWithVideo", "Undo-after-fail with a video", "bool", true, "P1", ["ads", "retention"]),
    ] }],
}
```
Check the `announce.*` key names against the blueprint before publishing (this build reads `announce.enabled/title/text/button/link`).
Built-in defaults live in `LiveOps.DEFAULTS` and must match the blueprint.
