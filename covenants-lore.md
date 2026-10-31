# REPLICANT: Covenants of the Dying World

> *"You really are a strange little thing, aren't you~? Flesh and blood, and yet stitched together from the wishes of a world that already ended once."*  
> — **Notes of the Record-Keeper** (`LoreConfig.luau`)

---

## 1. The Core Tension: The Sisyphean World

In singleplayer RPGs, the confrontation with the Void ends in a final choice: seal it away, embrace the corruption, or walk away into the ruins. 

In **REPLICANT**, because the world is a persistent multiplayer sandbox, **the endings are not cutscenes—they are living Covenants you align with, swear fealty to, and inhabit.**

```mermaid
flowchart TD
    Void["The Subterranean Ocean / The Void"]
    Azim["The Azim Seal (First King Kept)"]
    Spires["Ancient Spires (Catalytic Soul-Furnaces)"]
    Liturgy["Living Prayer / Liturgy (250 L per Teleport)"]
    
    Void -->|Rising Pressure| Azim
    Liturgy -->|Tithe of the Fallen| Spires
    Spires -->|Suppresses & Binds| Void

    subgraph Covenants ["The Three Living Vows"]
        Wardens["The Illyrian Wardens\n(Hunters: Burn souls to hold the line)"]
        Apostles["The Apostles of Ruin\n(Cult: Shatter the seals for Archon ascension)"]
        Cradle["The Verdant Cradle\n(Neutrals: Embrace cosmic rot & compost)"]
    end

    Wardens -.->|Feeds| Spires
    Apostles -.->|Chisels| Azim
    Cradle -.->|Roots into| Void
```

### The Dark Truth of the Spires
The player awakens as a **Replicant** tasked with driving back the encroaching dark. But the world's salvation is an illusion:
- **The Spires are not holy guardians; they are soul-furnaces.** Built by ancient Illyria to siphon the bedrock, they burn **Liturgy**—the spiritual lifeblood of living vessels—to compress and hold back the void tide.
- This is already exposed in existing mechanics: **every Spire teleport costs 250 Liturgy** (`SpireConfig.TeleportCost = 250`), and Boss Shrines demand 500 Liturgy. Fast travel is not magic; it is feeding the machine.
- Every effort to "save" the world merely feeds more mortal essence into an ancient furnace that delays an inevitable cosmic collapse.

---

## 2. The Three Covenants

````carousel
![Lady Morrighan - Leader of the Illyrian Wardens](C:/Users/dawid/.gemini/antigravity/brain/b48e63a4-98be-440e-a795-975651ff0f06/morrighan.png)
<!-- slide -->
![First Apostle Malakor - Leader of the Apostles of Ruin](C:/Users/dawid/.gemini/antigravity/brain/b48e63a4-98be-440e-a795-975651ff0f06/malakor.png)
<!-- slide -->
![Matron Elora - Leader of The Verdant Cradle](C:/Users/dawid/.gemini/antigravity/brain/b48e63a4-98be-440e-a795-975651ff0f06/elora.png)
````

```mermaid
classDiagram
    class IllyrianWardens {
        +Leader: Lady Morrighan
        +Mentor: Sidurgu (Last Sane Abysswalker)
        +Hub: Vael's Rest (Sanctuary)
        +Warzone: Fort Dusk Ruins (Overrun)
        +Doctrine: Hold the line by any sacrifice
        +Currency: Sanctified Liturgy
        +Capstone: Radiant Aegis & Banner
        +Secret: Spires run on the blood of garrisons
    }
    class ApostlesOfRuin {
        +Leader: First Apostle Malakor
        +Origin: Hierophant Caelis (Fallen at the Azim)
        +Hub: Azim Perimeter Camp
        +Doctrine: Transmute frail flesh into Archons
        +Currency: Pure Ichor / Abyssal Shards
        +Capstone: Void Archon Form
        +Secret: Ascension is bottomless unmaking
    }
    class VerdantCradle {
        +Leader: Matron Elora
        +Hub: The Verdant Wound
        +Doctrine: The Void is natural rot & compost
        +Currency: Verdant Spores / Seeds
        +Capstone: Living Briar / Stonehide
        +Secret: Peace demands losing one's identity
    }
```

---

### I. The Illyrian Wardens (The Void Hunters)
*“Die in the armor you were given.”*

![Lady Morrighan](C:/Users/dawid/.gemini/antigravity/brain/b48e63a4-98be-440e-a795-975651ff0f06/morrighan.png)

* **Sanctuary & Bastion**: **Vael's Rest** (`-486, 127, 576`), the firelit settlement of watchfires, surviving squires, and stone tablets honoring those the roads forgot.
* **The Overrun Warzone**: **Fort Dusk** (`-881, 68, -1027`). The garrison fell long ago and is now overrun with corrupted order knights. Wardens treat the ruins as their proving ground—marching in from Vael's Rest to put their hollowed brothers to rest and cleanse incursion rifts.
* **Leadership & Figures**:
  - **Leader**: **Lady Morrighan**, Commander of the Vigil. Slender, imposing silhouette clad in heavy blackened steel, horned beast-skull pauldrons, curved horns swept back, and wild pale hair obscuring her face. She carries a long, winged ceremonial spear wrapped in red silk, standing guard beside the Vael's Rest Spire. Unyielding and fiercely protective of the living.
  - **The Veteran Mentor**: **Sidurgu**, the last sane **Abysswalker**. The Abysswalkers were once the elite vanguard who dove directly into the deepest subterranean chasms. The order shattered when Hierophant Caelis drank too deep, succumbed to madness, and marched her disciples toward the Spire of the Azim to crack the seal. Sidurgu abandoned the zealots before the fall, returning to Vael's Rest as a grim, cynical veteran.
* **Worldview**: The Void is an existential cancer. Humanity’s remaining cities (Redmore, Vael's Rest) must be fortified at any cost. Every rift closed is a second bought for mortal kind.
* **The Bitter Confession**:
  > *"Hadrien didn't die defending the road, kid. The high command never sent a relief column because the garrison was the fuel. The Spire of Fort Dusk didn't ignite until five hundred men were dead inside the yard. You think you're fighting to save them? You're just stoking the furnace."* — Sidurgu
* **Rite Progression & Capstone**:
  - **Focus**: Heavy poise, defensive guard stamina, executioner strikes, radiant litanies.
  - **Capstone Form**: **Radiant Aegis & Banner** — A blazing, cold-light spectral standard manifested upon the back, dramatically increasing parry stun windows and granting party-wide defense buffs.
* **Spoils**: Sanctified Liturgy and ancient Order medals.

---

### II. The Apostles of Ruin (The Void Cult)
*“Blessed be the twelve who drank the Void and became Archons.”*

![First Apostle Malakor](C:/Users/dawid/.gemini/antigravity/brain/b48e63a4-98be-440e-a795-975651ff0f06/malakor.png)

* **Seat & Sanctuary**: The **Azim Perimeter Camp** east of Redmore (`2800, 147, -3260`) and the subterranean crevices leading toward the Hollow.
* **Leadership & Figures**:
  - **Leader**: **First Apostle Malakor**, the Mouth of Ruin. A menacing figure swathed in an impenetrable shadowed cowl with a completely faceless abyss beneath. He wears horned fiend-skull pauldrons and charcoal-grey voidwalker armor laced with luminescent violet circuitry pulsing along his collar and forearms. He organizes the extraction of rift overflows and preaches ascension through dissolution.
  - **The Transcended Icon**: **Hierophant Caelis**, who led the original plunge into the Azim rifts and now exists as a hollowed boss entity.
* **Worldview**: Mortals are false vessels stitched together from the echoes of a dead era. The Spires are artificial shackles keeping humanity in a prolonged state of agonizing rot. Tearing open the Azim Seal and drinking from the rifts allows the faithful to transcend mortal limits and ascend as primordial **Archons of the Deep**.
* **The Bitter Reality**: Those who drink too deep do not sleep; their minds shatter into bottomless dark. The "Archon" form is glorious, terrifying, and irreversible madness.
* **Rite Progression & Capstone**:
  - **Focus**: High mobility, unmaking slash effects, Void Ichor siphon, rift-step dashes.
  - **Capstone Form**: **Void Archon Form** — The vessel partially dissolves into violet smoke, black ichor feathers, and abyssal eye motes, gaining lifesteal on downed targets and Void shockwaves on critical hits.
* **Spoils**: Raw Ichor, Void Shards, and Abyssal Trinkets.

---

### III. The Verdant Cradle (The Ecological Neutralists)
*“Wood for patience. Stone for weight. The soil takes all things in time.”*

![Matron Elora](C:/Users/dawid/.gemini/antigravity/brain/b48e63a4-98be-440e-a795-975651ff0f06/elora.png)

* **Seat & Sanctuary**: Deep within the primordial canopy of **The Verdant Wound** (`421, 197, -2648`), nestled among towering petrified roots and quiet moss pools.
* **Leader**: **Matron Elora**, Tender of the Loam. An ancient, serene Elezen with long, pointed ears and cascading silver hair veiling her eyes. She wears an immaculate high-collared white coat with intricate silver cords beneath a dark duster mantle. Completely unmoved by human wars or apocalyptic panics, she speaks with the quiet cadence of shifting earth.
* **Worldview**: The Void is neither demon nor savior. It is cosmic compost. When a tree falls, mushrooms grow; when a world dies, the dark breaks down its bones so new life can emerge thousands of years later. The Wardens' war is futile denial; the Apostles' rush is childish frenzy. Let nature take its course.
* **The Bitter Reality**: The Elezen amalgams are beings born of agonizing hybridization—wood fused with stone and living marrow ("it hated being two things at once"). The Cradle's tranquility requires surrendering all ego, memory, and ambition to the rotting loam.
* **Rite Progression & Capstone**:
  - **Focus**: Super-armor, environmental regeneration, root-tethers, sustained attrition.
  - **Capstone Form**: **Living Briar & Stonehide** — Bark and quartz crystals erupt from the skin; knockback resistance is maximized, and enemy strikes trigger retaliatory thorny roots.
* **Spoils**: Petrified Seeds, Amber Droplets, and Verdant Spores.

---

## 3. World Systems & Mechanical Integration

### 1. Curio Merchant Maren: The Blind Broker
- Located at Redmore (`589, 133, -3183`), **Maren** is the consummate neutral survivor.
- Through `MerchantServer.server.luau` and `TrinketConfig.luau`, Maren buys relics and trinkets for Liturgy and bonus Void Shards (`Ichor`).
- She trades freely with Wardens, Cultists, and Cradle hermits. She is neither deceived by the Wardens' heroism nor seduced by Caelis's madness. She knows the world is trapped in a loop and treats survival as a business transaction.

### 2. Party Dynamics: The Pragmatic Truce
- Built directly on top of `PartyService`:
  - Up to 4 players per party.
  - Allies deal 10% damage, cannot stun each other (`StunImmuneUntil`), and share kill credit within 150 studs.
- **Divergent Spoils**: Players of opposing covenants can party together to challenge story bosses (Castellan, Mara, Caelis, Aelana) and world rifts without faction lockouts. However, upon clearing the encounter, **each player's rewards convert into their covenant's currency** (Sanctified Liturgy, Pure Ichor, or Verdant Seeds).

### 3. The Apostate & Bounty Board System
- **Heresy & Defection**: A player can betray their covenant by swearing an oath at a rival altar.
- **The Brand of the Apostate**:
  - Defecting places a blood-mark on the player.
  - Their name and level are posted to the **Redmore Bounty Board** alongside elite rotating world mobs.
  - Rival players and NPC Inquisitors can hunt them for rare covenant tokens.
- **Penance**: To clear the bounty, the apostate must pay a heavy tithe of Void Shards (`Ichor`) or Liturgy to their abandoned faction's altar.

### 4. Lineage Freedom & Personal Ascendance (Rebirth)
- **Total Race Freedom**: Racial lineages (Epic: *Marasi*, *Seer*; Legendary: *Maw*, *Ancestor*, *Aegir*) are completely detached from covenant vows. A Maw may fight under the Order's banner; an Aegir may fall to Caelis's apostles.
- **The Sisyphean Climax (Lineage Rebirth)**:
  - When a player reaches the highest covenant devotion rank, they unlock their **Personal Ascendance Rite**.
  - Performing the rite sacrifices their accumulated mastery in a climactic covenant ritual at their monument (Fort Dusk Spire, the Azim Seal, or the Heart of the Wound).
  - The Replicant prestiges, earning a permanent **Heirloom Relic** (cosmetic aura title / weapon skin) before reawakening at Vael's Rest—thrust right back into the unending cycle.

### 5. Spire Respawn Checkpoints (The Bonfire Mechanics)
- **Soul-Tethering to Stone**: When a Replicant rests or attunes to any Spire (`SpireHandler.server.luau`), their spiritual imprint is bound to that stone (`LastSpireRested`).
- **Resurrection at the Last Spire**: Upon death or world respawn (`mainGameHandler.server.luau`), the player no longer resets to the default race spawn point; they materialize safely before the last Spire they rested at.
- **Visual Feedback**: Resting at or attuning to a Spire triggers an on-screen notification (`"Spawn point set."`), echoing classic Souls *Bonfire Lit* feedback.
