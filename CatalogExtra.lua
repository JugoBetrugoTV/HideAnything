--[[
    HideAnything - CatalogExtra.lua
    More things to hide: modern + classic frames, class resources, individual
    micro-menu buttons, extra CVars and border art.

    Every entry here carries `ifExists = true`: it is offered only where the
    running client really has that frame / CVar / texture (see
    HA:IsEntryAvailable). That is what keeps this list safe on WoW Forever,
    Retail and the Classic clients alike - a name a client does not know simply
    never shows up, and /hide forever has nothing to complain about.

    Entries are inserted after an existing catalog entry (the last one of the
    section they belong to), so the list keeps its grouping.
]]

local AddonName, HA = ...

---------------------------------------------------------------------------
-- Entry builders: kind is "name" (frame), "cvar", "texture" or "group"
---------------------------------------------------------------------------
local function E(kind, key, en, de, fr, es, ru, it, frames)
    local entry = {
        [kind] = key,
        label = en, labelDE = de, labelFR = fr, labelES = es, labelRU = ru, labelIT = it,
        ifExists = true,
    }
    if frames then entry.frames = frames end
    return entry
end

local function S(en, de, fr, es, ru, it)
    return { section = true, label = en, labelDE = de, labelFR = fr, labelES = es, labelRU = ru, labelIT = it }
end

-- World text (the purple XP popup, stagger numbers and the other floating text
-- Blizzard draws in the world) is not combat text, so none of the combat-text
-- CVars touches it. The one reported way to get rid of it is a huge text scale,
-- which pushes it out of view. It is not a switch, so this entry carries its own
-- hide / show values; the player's own scale is remembered and put back.
-- UNVERIFIED in the game client: shipped as beta, see the changelog.
local worldText = E("cvar", "WorldTextScale_v2",
    "World Text / XP Popups (beta)", "Welt-Text / EP-Popups (Beta)", "Texte du monde / XP (bêta)",
    "Texto del mundo / XP (beta)", "Текст мира / опыт (бета)", "Testo del mondo / XP (beta)")
worldText.hideValue = "1000"
worldText.showValue = "1"

---------------------------------------------------------------------------
-- Additions: { after = <key of an existing entry>, <entries...> }
---------------------------------------------------------------------------
local ADDITIONS = {

    -- Unit Frames ---------------------------------------------------------
    { after = "PartyFrame",
        E("group", "ClassicPartyFrames", "Party Frames (Classic)", "Gruppen-Frames (Classic)", "Cadres de groupe (Classic)", "Marcos de grupo (Classic)", "Фреймы группы (Classic)", "Riquadri gruppo (Classic)",
            { "PartyMemberFrame1", "PartyMemberFrame2", "PartyMemberFrame3", "PartyMemberFrame4" }),
        E("name", "CompactPartyFrame", "Compact Party Frame", "Kompakter Gruppen-Frame", "Cadre de groupe compact", "Marco de grupo compacto", "Компактный фрейм группы", "Riquadro gruppo compatto"),
        E("name", "PetFrameHappiness", "Pet Happiness", "Begleiter-Zufriedenheit", "Humeur du familier", "Felicidad de mascota", "Настроение питомца", "Felicità del famiglio"),
        E("name", "TargetFrameSpellBar", "Target Cast Bar (frame)", "Ziel-Zauberleiste (Frame)", "Incantation de la cible (cadre)", "Lanzamiento del objetivo (marco)", "Полоса заклинаний цели", "Incantesimo bersaglio (riquadro)"),
        E("name", "FocusFrameSpellBar", "Focus Cast Bar (frame)", "Fokus-Zauberleiste (Frame)", "Incantation du focus (cadre)", "Lanzamiento del foco (marco)", "Полоса заклинаний фокуса", "Incantesimo focus (riquadro)"),
        E("name", "PetCastingBarFrame", "Pet Cast Bar", "Begleiter-Zauberleiste", "Incantation du familier", "Lanzamiento de mascota", "Полоса заклинаний питомца", "Incantesimo famiglio"),
    },

    -- Class Resources (new section) ---------------------------------------
    { after = "ClassNameplateManaBarFrame",
        S("Class Resources", "Klassenressourcen", "Ressources de classe", "Recursos de clase", "Ресурсы класса", "Risorse di classe"),
        E("name", "PaladinPowerBarFrame", "Holy Power", "Heilige Kraft", "Puissance sacrée", "Poder sagrado", "Сила Света", "Potere sacro"),
        E("name", "WarlockPowerFrame", "Soul Shards", "Seelensplitter", "Fragments d'âme", "Fragmentos de alma", "Осколки души", "Frammenti d'anima"),
        E("name", "MageArcaneChargesFrame", "Arcane Charges", "Arkane Ladungen", "Charges des arcanes", "Cargas arcanas", "Чародейские заряды", "Cariche arcane"),
        E("name", "MonkHarmonyBarFrame", "Chi", "Chi", "Chi", "Chi", "Ци", "Chi"),
        E("name", "MonkStaggerBar", "Stagger Bar", "Staffelungsleiste", "Barre de report", "Barra de aplazamiento", "Шкала пошатывания", "Barra dilazione"),
        E("name", "EssencePlayerFrame", "Essence", "Essenz", "Essence", "Esencia", "Эссенция", "Essenza"),
        E("name", "ComboPointPlayerFrame", "Combo Points (Rogue)", "Combopunkte (Schurke)", "Points de combo (voleur)", "Puntos de combo (pícaro)", "Приёмы в серии (разбойник)", "Punti combo (ladro)"),
        E("name", "DruidComboPointBarFrame", "Combo Points (Druid)", "Combopunkte (Druide)", "Points de combo (druide)", "Puntos de combo (druida)", "Приёмы в серии (друид)", "Punti combo (druido)"),
        E("name", "ComboFrame", "Combo Points (Classic)", "Combopunkte (Classic)", "Points de combo (Classic)", "Puntos de combo (Classic)", "Приёмы в серии (Classic)", "Punti combo (Classic)"),
    },

    -- Action Bars ---------------------------------------------------------
    { after = "MainMenuBarRightEndCap",
        E("name", "MainMenuBarVehicleLeaveButton", "Leave Vehicle Button", "Fahrzeug-verlassen-Knopf", "Bouton quitter le véhicule", "Botón salir del vehículo", "Кнопка выхода из транспорта", "Pulsante esci dal veicolo"),
        E("group", "ActionBarPaging", "Bar Page Arrows & Number", "Seitenpfeile & Zahl der Leiste", "Flèches et numéro de page", "Flechas y número de página", "Стрелки и номер страницы", "Frecce e numero pagina",
            { "ActionBarUpButton", "ActionBarDownButton", "MainMenuBarPageNumber" }),
        E("name", "MainActionBar.EndCaps", "Bar Gryphons (Modern)", "Leisten-Greifen (modern)", "Griffons de barre (moderne)", "Grifos de barra (moderno)", "Грифоны панели (новый)", "Grifoni barra (moderno)"),
        E("name", "MainActionBar.BorderArt", "Bar Border Art (Modern)", "Leistenrahmen (modern)", "Bordure de barre (moderne)", "Borde de barra (moderno)", "Рамка панели (новый)", "Bordo barra (moderno)"),
        E("name", "MainMenuBarPerformanceBarFrame", "Latency Bar", "Latenzleiste", "Barre de latence", "Barra de latencia", "Индикатор задержки", "Barra latenza"),
        E("name", "KeyRingButton", "Keyring Button", "Schlüsselbund-Knopf", "Bouton porte-clés", "Botón de llavero", "Кнопка связки ключей", "Pulsante portachiavi"),
        E("name", "MainMenuExpBar", "XP Bar (Classic)", "EP-Leiste (Classic)", "Barre d'XP (Classic)", "Barra de XP (Classic)", "Полоса опыта (Classic)", "Barra XP (Classic)"),
        E("name", "ReputationWatchBar", "Reputation Bar (Classic)", "Ruf-Leiste (Classic)", "Barre de réputation (Classic)", "Barra de reputación (Classic)", "Полоса репутации (Classic)", "Barra reputazione (Classic)"),
    },

    -- Micro Menu Buttons (new section) ------------------------------------
    { after = "ContainerFrameCombinedBags",
        S("Micro Menu Buttons", "Mikromenü-Knöpfe", "Boutons du micro menu", "Botones del micro menú", "Кнопки микроменю", "Pulsanti micro menu"),
        E("name", "CharacterMicroButton", "Character", "Charakter", "Personnage", "Personaje", "Персонаж", "Personaggio"),
        E("name", "ProfessionMicroButton", "Professions", "Berufe", "Métiers", "Profesiones", "Профессии", "Professioni"),
        E("name", "PlayerSpellsMicroButton", "Talents & Spellbook", "Talente & Zauberbuch", "Talents et grimoire", "Talentos y libro de hechizos", "Таланты и книга заклинаний", "Talenti e libro incantesimi"),
        E("name", "SpellbookMicroButton", "Spellbook", "Zauberbuch", "Grimoire", "Libro de hechizos", "Книга заклинаний", "Libro incantesimi"),
        E("name", "TalentMicroButton", "Talents", "Talente", "Talents", "Talentos", "Таланты", "Talenti"),
        E("name", "AchievementMicroButton", "Achievements", "Erfolge", "Hauts faits", "Logros", "Достижения", "Imprese"),
        E("name", "QuestLogMicroButton", "Quest Log", "Questlog", "Journal de quêtes", "Registro de misiones", "Журнал заданий", "Registro missioni"),
        E("name", "GuildMicroButton", "Guild", "Gilde", "Guilde", "Hermandad", "Гильдия", "Gilda"),
        E("name", "SocialsMicroButton", "Social", "Soziales", "Social", "Social", "Общение", "Sociale"),
        E("name", "LFDMicroButton", "Group Finder", "Gruppensuche", "Recherche de groupe", "Buscador de grupos", "Поиск группы", "Ricerca gruppo"),
        E("name", "CollectionsMicroButton", "Collections", "Sammlungen", "Collections", "Colecciones", "Коллекции", "Collezioni"),
        E("name", "EJMicroButton", "Adventure Guide", "Abenteuerführer", "Guide de l'aventure", "Guía de aventura", "Путеводитель", "Guida all'avventura"),
        E("name", "HousingMicroButton", "Housing", "Wohnen", "Logement", "Vivienda", "Жильё", "Alloggio"),
        E("name", "WorldMapMicroButton", "World Map", "Weltkarte", "Carte du monde", "Mapa del mundo", "Карта мира", "Mappa del mondo"),
        E("name", "MainMenuMicroButton", "Game Menu", "Spielmenü", "Menu du jeu", "Menú del juego", "Игровое меню", "Menu di gioco"),
    },

    -- Chat ----------------------------------------------------------------
    { after = "VoiceChatHeadsetButton",
        E("name", "ChatFrameChannelButton", "Chat Channels Button", "Chatkanal-Knopf", "Bouton des canaux", "Botón de canales", "Кнопка каналов", "Pulsante canali"),
        E("name", "ChatFrame1ButtonFrame", "Chat Scroll Buttons", "Chat-Scrollknöpfe", "Boutons de défilement", "Botones de desplazamiento", "Кнопки прокрутки чата", "Pulsanti scorrimento chat"),
        E("group", "VoiceChatButtons", "Voice Mute/Deafen Buttons", "Sprach-Stumm/Taub-Knöpfe", "Boutons muet/sourd", "Botones silenciar/ensordecer", "Кнопки микрофона/звука", "Pulsanti muto/sordo",
            { "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton" }),
        E("name", "FriendsMicroButton", "Chat Social Button", "Chat-Sozial-Knopf", "Bouton social du chat", "Botón social del chat", "Кнопка друзей в чате", "Pulsante social chat"),
        E("name", "BNToastFrame", "Battle.net Toast Popup", "Battle.net-Einblendung", "Notification Battle.net", "Aviso de Battle.net", "Уведомление Battle.net", "Notifica Battle.net"),
    },

    -- Buffs & Auras -------------------------------------------------------
    { after = "TotemFrame",
        E("name", "TemporaryEnchantFrame", "Weapon Enchant Buffs", "Waffenverzauberungs-Buffs", "Améliorations d'arme", "Mejoras de arma", "Усиления оружия", "Potenziamenti arma"),
        E("cvar", "buffDurations", "Buff Duration Text", "Buff-Dauertext", "Durée des effets", "Duración de mejoras", "Время действия баффов", "Durata potenziamenti"),
    },

    -- Combat Text ---------------------------------------------------------
    { after = "floatingCombatTextFriendlyHealers",
        E("cvar", "floatingCombatTextPetMeleeDamage", "Pet Melee Damage", "Begleiter-Nahkampfschaden", "Dégâts de mêlée du familier", "Daño cuerpo a cuerpo de mascota", "Урон питомца в ближнем бою", "Danni mischia famiglio"),
        E("cvar", "floatingCombatTextPetSpellDamage", "Pet Spell Damage", "Begleiter-Zauberschaden", "Dégâts de sorts du familier", "Daño de hechizos de mascota", "Урон заклинаний питомца", "Danni incantesimi famiglio"),
        E("cvar", "floatingCombatTextCombatDamageAllAutos", "All Auto-Attack Numbers", "Alle Autohit-Zahlen", "Tous les coups automatiques", "Todos los autoataques", "Все автоатаки", "Tutti gli attacchi automatici"),
        E("cvar", "floatingCombatTextCombatLogPeriodicSpells", "Periodic Damage (DoT) Numbers", "Schaden-über-Zeit-Zahlen", "Dégâts périodiques", "Daño periódico", "Периодический урон", "Danni periodici"),
        E("cvar", "floatingCombatTextSpellMechanics", "Spell Mechanics (Self)", "Zaubermechaniken (selbst)", "Mécaniques de sort (soi)", "Mecánicas de hechizo (propias)", "Механики заклинаний (свои)", "Meccaniche incantesimi (proprie)"),
        E("cvar", "floatingCombatTextSpellMechanicsOther", "Spell Mechanics (Others)", "Zaubermechaniken (andere)", "Mécaniques de sort (autres)", "Mecánicas de hechizo (otros)", "Механики заклинаний (чужие)", "Meccaniche incantesimi (altri)"),
        E("cvar", "floatingCombatTextCombatHealingAbsorbSelf", "Absorb Numbers (Self)", "Absorptionszahlen (selbst)", "Absorptions (soi)", "Absorciones (propias)", "Поглощение (своё)", "Assorbimenti (propri)"),
        E("cvar", "floatingCombatTextCombatHealingAbsorbTarget", "Absorb Numbers (Target)", "Absorptionszahlen (Ziel)", "Absorptions (cible)", "Absorciones (objetivo)", "Поглощение (цель)", "Assorbimenti (bersaglio)"),
        E("cvar", "floatingCombatTextDamageReduction", "Resist / Block Numbers", "Resist-/Blockzahlen", "Résistances / blocages", "Resistencias / bloqueos", "Сопротивление / блок", "Resistenze / blocchi"),
        worldText,
    },

    -- Nameplates ----------------------------------------------------------
    { after = "nameplateMaxScale",
        E("cvar", "nameplateShowEnemyGuardians", "Enemy Guardian Nameplates", "Gegn. Wächter-Namensplaketten", "Plaques des gardiens ennemis", "Placas de guardianes enemigos", "Таблички вражеских стражей", "Targhette guardiani nemici"),
        E("cvar", "nameplateShowEnemyTotems", "Enemy Totem Nameplates", "Gegn. Totem-Namensplaketten", "Plaques des totems ennemis", "Placas de tótems enemigos", "Таблички вражеских тотемов", "Targhette totem nemici"),
        E("cvar", "nameplateShowFriendlyBuffs", "Buffs on Friendly Plates", "Buffs auf freundl. Plaketten", "Buffs sur plaques alliées", "Mejoras en placas amistosas", "Баффы на табличках союзников", "Potenziamenti su targhette amiche"),
        E("cvar", "nameplateShowOffscreen", "Off-Screen Target Plate", "Namensplakette außerhalb Bild", "Plaque hors écran", "Placa fuera de pantalla", "Табличка за экраном", "Targhetta fuori schermo"),
        E("cvar", "showNameplateLoseAggroFlash", "Aggro Loss Flash", "Aggro-Verlust-Blinken", "Flash de perte d'aggro", "Destello por pérdida de amenaza", "Вспышка потери угрозы", "Lampo perdita aggro"),
        E("cvar", "threatShowNumeric", "Threat Percent (Target)", "Bedrohungs-Prozent (Ziel)", "Pourcentage de menace", "Porcentaje de amenaza", "Процент угрозы", "Percentuale minaccia"),
    },

    -- Names & Titles ------------------------------------------------------
    { after = "UnitNameNonCombatCreatureName",
        E("cvar", "UnitNameHostleNPC", "Hostile NPC Names", "Namen feindlicher NPCs", "Noms des PNJ hostiles", "Nombres de PNJ hostiles", "Имена враждебных NPC", "Nomi PNG ostili"),
        E("cvar", "UnitNameInteractiveNPC", "Interactive NPC Names", "Namen interaktiver NPCs", "Noms des PNJ interactifs", "Nombres de PNJ interactivos", "Имена интерактивных NPC", "Nomi PNG interattivi"),
        E("cvar", "UnitNameFriendlySpecialNPCName", "Special NPC Names", "Namen spezieller NPCs", "Noms des PNJ spéciaux", "Nombres de PNJ especiales", "Имена особых NPC", "Nomi PNG speciali"),
        E("cvar", "UnitNameEnemyTotemName", "Enemy Totem Names", "Namen gegnerischer Totems", "Noms des totems ennemis", "Nombres de tótems enemigos", "Имена вражеских тотемов", "Nomi totem nemici"),
    },

    -- Sound ---------------------------------------------------------------
    { after = "Sound_EnablePetSounds",
        E("cvar", "Sound_EnableSoundWhenGameIsInBG", "Sound in Background", "Ton im Hintergrund", "Son en arrière-plan", "Sonido en segundo plano", "Звук в фоне", "Audio in background"),
        E("cvar", "Sound_EnableReverb", "Reverb", "Hall", "Réverbération", "Reverberación", "Реверберация", "Riverbero"),
        E("cvar", "Sound_EnableDSPEffects", "Sound DSP Effects", "DSP-Soundeffekte", "Effets DSP", "Efectos DSP", "DSP-эффекты", "Effetti DSP"),
        E("cvar", "Sound_EnablePetBattleMusic", "Pet Battle Music", "Haustierkampf-Musik", "Musique des combats de mascottes", "Música de duelo de mascotas", "Музыка битв питомцев", "Musica scontri mascotte"),
    },

    -- Gameplay Options ----------------------------------------------------
    { after = "scriptErrors",
        E("cvar", "AutoPushSpellToActionBar", "Auto-Place New Spells", "Neue Zauber autom. platzieren", "Placer auto. les nouveaux sorts", "Colocar hechizos nuevos", "Авторазмещение заклинаний", "Posiziona nuovi incantesimi"),
        E("cvar", "displayFreeBagSlots", "Free Bag Slot Counter", "Zähler freier Taschenplätze", "Compteur d'emplacements libres", "Contador de huecos libres", "Счётчик свободных ячеек", "Contatore slot liberi"),
        E("cvar", "cooldownViewerEnabled", "Cooldown Manager (system)", "Abklingzeitmanager (System)", "Gestionnaire de recharges (système)", "Gestor de reutilizaciones (sistema)", "Менеджер перезарядок (система)", "Gestione ricariche (sistema)"),
    },

    -- Raid & Party --------------------------------------------------------
    { after = "showArenaEnemyFrames",
        E("cvar", "raidFramesDisplayAggroHighlight", "Raid Aggro Highlight", "Raid-Aggro-Hervorhebung", "Surbrillance d'aggro (raid)", "Resaltado de amenaza (banda)", "Подсветка угрозы (рейд)", "Evidenziazione aggro (raid)"),
        E("cvar", "raidFramesDisplayIncomingHeals", "Raid Incoming Heals", "Raid: eingehende Heilung", "Soins entrants (raid)", "Sanación entrante (banda)", "Входящее лечение (рейд)", "Cure in arrivo (raid)"),
        E("cvar", "raidOptionDisplayMainTankAndAssist", "Raid Main Tank / Assist", "Raid: Haupttank/Assistenz", "Tank principal / assist", "Tanque principal / ayudante", "Танки и помощники", "Tank principale / assistente"),
        E("cvar", "raidOptionDisplayPets", "Raid Pets", "Raid-Begleiter", "Familiers du raid", "Mascotas de banda", "Питомцы рейда", "Famigli raid"),
        E("cvar", "showPartyBackground", "Party Frame Background", "Gruppen-Frame-Hintergrund", "Fond des cadres de groupe", "Fondo de marcos de grupo", "Фон фреймов группы", "Sfondo riquadri gruppo"),
    },

    -- Social & Chat Options -----------------------------------------------
    { after = "removeChatDelay",
        E("cvar", "showToastWindow", "Battle.net Toasts (all)", "Battle.net-Einblendungen (alle)", "Notifications Battle.net (toutes)", "Avisos de Battle.net (todos)", "Уведомления Battle.net (все)", "Notifiche Battle.net (tutte)"),
        E("cvar", "showToastConversation", "Conversation Toast", "Unterhaltungs-Einblendung", "Notification de conversation", "Aviso de conversación", "Уведомление о беседе", "Notifica conversazione"),
    },

    -- Map & Navigation ----------------------------------------------------
    { after = "AddonCompartmentFrame",
        E("name", "MinimapCluster.BorderTop", "Minimap Top Bar (Zone)", "Minimap-Kopfleiste (Zone)", "Barre supérieure de la minicarte", "Barra superior del minimapa", "Верхняя панель миникарты", "Barra superiore minimappa"),
        E("name", "MinimapCluster.ZoneTextButton", "Minimap Zone Button", "Minimap-Zonenknopf", "Bouton de zone", "Botón de zona", "Кнопка зоны", "Pulsante zona"),
        E("name", "MinimapCluster.Tracking", "Tracking Button (Modern)", "Verfolgungs-Knopf (modern)", "Bouton de pistage (moderne)", "Botón de rastreo (moderno)", "Кнопка отслеживания (новый)", "Pulsante tracciamento (moderno)"),
        E("name", "MinimapCluster.InstanceDifficulty", "Instance Difficulty (Modern)", "Instanzschwierigkeit (modern)", "Difficulté d'instance (moderne)", "Dificultad de instancia (moderno)", "Сложность подземелья (новый)", "Difficoltà istanza (moderno)"),
        E("name", "MinimapCluster.IndicatorFrame", "Mail & Crafting Order Icons", "Post- & Handwerksauftrags-Symbole", "Icônes courrier et commandes", "Iconos de correo y encargos", "Значки почты и заказов", "Icone posta e ordini"),
        E("group", "MinimapZoomButtons", "Minimap Zoom Buttons", "Minimap-Zoomknöpfe", "Boutons de zoom de la minicarte", "Botones de zoom del minimapa", "Кнопки масштаба миникарты", "Pulsanti zoom minimappa",
            { "MinimapZoomIn", "MinimapZoomOut", "Minimap.ZoomIn", "Minimap.ZoomOut" }),
        E("name", "MiniMapBattlefieldFrame", "Battleground Queue Icon", "Schlachtfeld-Warteschlangen-Symbol", "Icône de file de champ de bataille", "Icono de cola de campo de batalla", "Значок очереди на поле боя", "Icona coda campo di battaglia"),
        E("name", "MiniMapLFGFrame", "Dungeon Finder Eye (Classic)", "Dungeonsuche-Auge (Classic)", "Œil de recherche (Classic)", "Ojo del buscador (Classic)", "Глаз поиска (Classic)", "Occhio ricerca (Classic)"),
        E("name", "MiniMapWorldMapButton", "Minimap World Map Button", "Weltkarten-Knopf (Minimap)", "Bouton carte du monde", "Botón de mapa del mundo", "Кнопка карты мира", "Pulsante mappa del mondo"),
        E("name", "QuestWatchFrame", "Quest Tracker (Classic)", "Quest-Tracker (Classic)", "Suivi de quêtes (Classic)", "Seguimiento de misiones (Classic)", "Отслеживание заданий (Classic)", "Tracciamento missioni (Classic)"),
        E("name", "WatchFrame", "Quest Tracker (TBC)", "Quest-Tracker (TBC)", "Suivi de quêtes (TBC)", "Seguimiento de misiones (TBC)", "Отслеживание заданий (TBC)", "Tracciamento missioni (TBC)"),
        E("name", "QuestTimerFrame", "Quest Timer", "Quest-Timer", "Minuteur de quête", "Temporizador de misión", "Таймер задания", "Timer missione"),
    },

    -- Alerts & Info -------------------------------------------------------
    { after = "WorldStateAlwaysUpFrame",
        E("name", "LowHealthFrame", "Low Health Screen Edge", "Rotes Randleuchten bei wenig Leben", "Bordure d'écran PV bas", "Borde de pantalla con vida baja", "Красная рамка при малом здоровье", "Bordo schermo salute bassa"),
        E("name", "ActionStatus", "Action Status Text", "Aktionsstatus-Text", "Texte d'état d'action", "Texto de estado de acción", "Текст состояния действия", "Testo stato azione"),
        E("name", "EncounterWarningsFrame", "Encounter Warnings", "Begegnungswarnungen", "Alertes de rencontre", "Avisos de encuentro", "Предупреждения боя", "Avvisi di incontro"),
    },

    -- Widgets & Misc ------------------------------------------------------
    { after = "ExtraActionBarFrame",
        E("name", "DamageMeter", "Damage Meter (Blizzard)", "Schadensmesser (Blizzard)", "Compteur de dégâts (Blizzard)", "Medidor de daño (Blizzard)", "Счётчик урона (Blizzard)", "Misuratore danni (Blizzard)"),
        E("name", "FramerateFrame", "FPS Display", "FPS-Anzeige", "Affichage des IPS", "Indicador de FPS", "Показатель FPS", "Indicatore FPS"),
    },

    -- Tutorials -----------------------------------------------------------
    { after = "showGameTips",
        E("cvar", "showNPETutorials", "New Player Tutorial Tips", "Neulings-Tutorial-Hinweise", "Conseils du tutoriel débutant", "Consejos del tutorial inicial", "Подсказки для новичков", "Suggerimenti tutorial iniziale"),
    },

    -- HUD Options ---------------------------------------------------------
    { after = "reticleOnTargetCastBar",
        E("cvar", "statusText", "Unit Frame Value Text", "Wertetext auf Frames", "Texte des valeurs", "Texto de valores", "Текст значений", "Testo valori"),
    },

    -- Decorations ---------------------------------------------------------
    { after = "StanceBarRight",
        E("texture", "PlayerFrameTexture", "Player Frame Border Art", "Spieler-Frame Rahmengrafik", "Bordure du cadre du joueur", "Borde del marco del jugador", "Рамка фрейма игрока", "Bordo riquadro giocatore"),
        E("texture", "TargetFrameTextureFrameTexture", "Target Frame Border Art", "Ziel-Frame Rahmengrafik", "Bordure du cadre de cible", "Borde del marco del objetivo", "Рамка фрейма цели", "Bordo riquadro bersaglio"),
        E("texture", "PetFrameTexture", "Pet Frame Border Art", "Begleiter-Frame Rahmengrafik", "Bordure du cadre du familier", "Borde del marco de mascota", "Рамка фрейма питомца", "Bordo riquadro famiglio"),
        E("texture", "PlayerRestIcon", "Resting Icon", "Ruhe-Symbol", "Icône de repos", "Icono de descanso", "Значок отдыха", "Icona riposo"),
        E("texture", "PlayerPVPIcon", "PvP Flag Icon", "PvP-Symbol", "Icône JcJ", "Icono JcJ", "Значок PvP", "Icona PvP"),
        E("texture", "PlayerLeaderIcon", "Leader Icon", "Anführer-Symbol", "Icône de chef", "Icono de líder", "Значок лидера", "Icona capogruppo"),
        E("texture", "PlayerAttackIcon", "Combat Icon", "Kampf-Symbol", "Icône de combat", "Icono de combate", "Значок боя", "Icona combattimento"),
        E("texture", "MinimapBorderTop", "Minimap Top Border (Classic)", "Minimap-Oberkante (Classic)", "Bordure supérieure (Classic)", "Borde superior (Classic)", "Верхняя рамка миникарты", "Bordo superiore minimappa"),
        E("texture", "ChatFrame1Background", "Chat Background", "Chat-Hintergrund", "Fond du chat", "Fondo del chat", "Фон чата", "Sfondo chat"),
        E("texture", "MainMenuBarArtFrameBackground", "Action Bar Background", "Aktionsleisten-Hintergrund", "Fond de la barre d'action", "Fondo de la barra de acción", "Фон панели действий", "Sfondo barra azioni"),
    },

    -- ===================================================================
    -- Second batch
    -- ===================================================================

    -- Modern unit frame parts (portraits, border art, indicators) ---------
    { after = "FocusFrameToT",
        E("texture", "PlayerFrame.PlayerFrameContainer.PlayerPortrait", "Player Portrait", "Spieler-Porträt", "Portrait du joueur", "Retrato del jugador", "Портрет игрока", "Ritratto giocatore"),
        E("texture", "TargetFrame.TargetFrameContainer.Portrait", "Target Portrait", "Ziel-Porträt", "Portrait de la cible", "Retrato del objetivo", "Портрет цели", "Ritratto bersaglio"),
        E("texture", "FocusFrame.TargetFrameContainer.Portrait", "Focus Portrait", "Fokus-Porträt", "Portrait du focus", "Retrato del foco", "Портрет фокуса", "Ritratto focus"),
        E("texture", "PlayerFrame.PlayerFrameContainer.FrameTexture", "Player Frame Border (Modern)", "Spieler-Rahmen (modern)", "Bordure du joueur (moderne)", "Borde del jugador (moderno)", "Рамка игрока (новый)", "Bordo giocatore (moderno)"),
        E("texture", "TargetFrame.TargetFrameContainer.FrameTexture", "Target Frame Border (Modern)", "Ziel-Rahmen (modern)", "Bordure de la cible (moderne)", "Borde del objetivo (moderno)", "Рамка цели (новый)", "Bordo bersaglio (moderno)"),
        E("texture", "FocusFrame.TargetFrameContainer.FrameTexture", "Focus Frame Border (Modern)", "Fokus-Rahmen (modern)", "Bordure du focus (moderne)", "Borde del foco (moderno)", "Рамка фокуса (новый)", "Bordo focus (moderno)"),
        E("name", "PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.HitIndicator", "Portrait Hit Numbers", "Porträt-Trefferzahlen", "Dégâts sur le portrait", "Números de golpe en el retrato", "Урон на портрете", "Numeri colpi sul ritratto"),
        E("texture", "PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.StatusTexture", "Player Status Glow", "Spieler-Statusglühen", "Lueur d'état du joueur", "Brillo de estado del jugador", "Свечение состояния игрока", "Alone di stato giocatore"),
        E("texture", "PlayerFrame.PlayerFrameContent.PlayerFrameContentContextual.LeaderIcon", "Leader Icon (Modern)", "Anführer-Symbol (modern)", "Icône de chef (moderne)", "Icono de líder (moderno)", "Значок лидера (новый)", "Icona capogruppo (moderno)"),
        E("texture", "PlayerFrame.PlayerFrameContent.PlayerFrameContentContextual.AttackIcon", "Combat Icon (Modern)", "Kampf-Symbol (modern)", "Icône de combat (moderne)", "Icono de combate (moderno)", "Значок боя (новый)", "Icona combattimento (moderno)"),
        E("texture", "PlayerFrame.PlayerFrameContent.PlayerFrameContentContextual.RoleIcon", "Role Icon (Player)", "Rollen-Symbol (Spieler)", "Icône de rôle (joueur)", "Icono de rol (jugador)", "Значок роли (игрок)", "Icona ruolo (giocatore)"),
        E("name", "PlayerFrame.PlayerFrameContent.PlayerFrameContentContextual.GroupIndicator", "Group Number Indicator", "Gruppennummer-Anzeige", "Indicateur de numéro de groupe", "Indicador de número de grupo", "Номер группы", "Indicatore numero gruppo"),
        E("texture", "TargetFrame.TargetFrameContent.TargetFrameContentMain.ReputationColor", "Target Reputation Color Bar", "Ziel-Rufband", "Bandeau de réputation de la cible", "Banda de reputación del objetivo", "Полоса репутации цели", "Banda reputazione bersaglio"),
        E("name", "PlayerFrameGroupIndicator", "Group Indicator (Classic)", "Gruppenanzeige (Classic)", "Indicateur de groupe (Classic)", "Indicador de grupo (Classic)", "Индикатор группы (Classic)", "Indicatore gruppo (Classic)"),
    },

    -- Alerts: banners, timeline, tickets -----------------------------------
    { after = "EncounterWarningsFrame",
        E("name", "EventToastManagerFrame", "Event Toast Banners", "Ereignis-Banner", "Bannières d'événement", "Pancartas de evento", "Баннеры событий", "Banner eventi"),
        E("name", "EncounterTimeline", "Encounter Timeline", "Begegnungs-Zeitleiste", "Chronologie de rencontre", "Cronología de encuentro", "Хронология боя", "Cronologia incontro"),
        E("name", "HelpOpenWebTicketButton", "GM Web Ticket Button", "GM-Ticket-Knopf", "Bouton ticket MJ", "Botón de ticket de MJ", "Кнопка обращения к ГМ", "Pulsante ticket GM"),
        E("name", "PlayerChoiceToggleButton", "Player Choice Button", "Entscheidungs-Knopf", "Bouton de choix", "Botón de elección", "Кнопка выбора", "Pulsante scelta"),

        S("Objective Tracker Parts", "Verfolgungsliste: Bereiche", "Suivi : sections", "Seguimiento: secciones", "Отслеживание: разделы", "Tracciamento: sezioni"),
        E("name", "QuestObjectiveTracker", "Quests", "Quests", "Quêtes", "Misiones", "Задания", "Missioni"),
        E("name", "CampaignQuestObjectiveTracker", "Campaign", "Kampagne", "Campagne", "Campaña", "Кампания", "Campagna"),
        E("name", "AchievementObjectiveTracker", "Achievements", "Erfolge", "Hauts faits", "Logros", "Достижения", "Imprese"),
        E("name", "ScenarioObjectiveTracker", "Scenario / Dungeon", "Szenario / Dungeon", "Scénario / donjon", "Escenario / mazmorra", "Сценарий / подземелье", "Scenario / spedizione"),
        E("name", "BonusObjectiveTracker", "Bonus Objectives", "Bonusziele", "Objectifs bonus", "Objetivos adicionales", "Дополнительные цели", "Obiettivi bonus"),
        E("name", "WorldQuestObjectiveTracker", "World Quests", "Weltquests", "Missions mondiales", "Misiones del mundo", "Локальные задания", "Missioni mondiali"),
        E("name", "ProfessionsRecipeTracker", "Tracked Recipes", "Verfolgte Rezepte", "Recettes suivies", "Recetas rastreadas", "Отслеживаемые рецепты", "Ricette tracciate"),
        E("name", "MonthlyActivitiesObjectiveTracker", "Traveler's Log", "Reiselog", "Journal du voyageur", "Diario del viajero", "Дневник путешественника", "Diario del viaggiatore"),
        E("name", "AdventureObjectiveTracker", "Adventure Tracking", "Abenteuer-Verfolgung", "Suivi d'aventure", "Seguimiento de aventura", "Отслеживание приключений", "Tracciamento avventura"),
    },

    -- Map extras and map pins ----------------------------------------------
    { after = "MinimapCluster.IndicatorFrame",
        E("name", "MinimapBackdrop", "Minimap Backdrop", "Minimap-Hintergrund", "Fond de la minicarte", "Fondo del minimapa", "Фон миникарты", "Sfondo minimappa"),
        E("texture", "MinimapCompassTexture", "Minimap Compass Ring", "Minimap-Kompassring", "Anneau de boussole", "Anillo de brújula", "Кольцо компаса", "Anello bussola"),
        E("name", "GarrisonLandingPageMinimapButton", "Landing Page Button (Old)", "Landing-Page-Knopf (alt)", "Bouton de page (ancien)", "Botón de página (antiguo)", "Кнопка раздела (старая)", "Pulsante pagina (vecchio)"),
    },
    { after = "QuestTimerFrame",
        E("cvar", "showDungeonEntrancesOnMap", "Dungeon Entrance Map Pins", "Dungeoneingänge auf der Karte", "Entrées de donjon sur la carte", "Entradas de mazmorra en el mapa", "Входы в подземелья на карте", "Ingressi spedizioni sulla mappa"),
        E("cvar", "showTamers", "Pet Tamer Map Pins", "Zähmer auf der Karte", "Dresseurs sur la carte", "Domadores en el mapa", "Тренеры питомцев на карте", "Addestratori sulla mappa"),
    },

    -- Gameplay / HUD CVars ---------------------------------------------------
    { after = "cooldownViewerEnabled",
        E("cvar", "softTargetIconEnemy", "Soft-Target Icon (Enemy)", "Soft-Target-Symbol (Feind)", "Icône de cible douce (ennemi)", "Icono de objetivo suave (enemigo)", "Значок мягкой цели (враг)", "Icona bersaglio morbido (nemico)"),
        E("cvar", "softTargetIconFriend", "Soft-Target Icon (Friend)", "Soft-Target-Symbol (Freund)", "Icône de cible douce (allié)", "Icono de objetivo suave (aliado)", "Значок мягкой цели (союзник)", "Icona bersaglio morbido (amico)"),
        E("cvar", "softTargetIconInteract", "Soft-Target Icon (Interact)", "Soft-Target-Symbol (Interaktion)", "Icône de cible douce (interaction)", "Icono de objetivo suave (interacción)", "Значок мягкой цели (действие)", "Icona bersaglio morbido (interazione)"),
        E("cvar", "occludedSilhouettePlayer", "Silhouette Behind Objects", "Silhouette hinter Objekten", "Silhouette derrière les objets", "Silueta tras objetos", "Силуэт за объектами", "Sagoma dietro gli oggetti"),
        E("cvar", "threatPlaySounds", "Threat Warning Sounds", "Bedrohungs-Warntöne", "Sons d'alerte de menace", "Sonidos de aviso de amenaza", "Звуки угрозы", "Suoni di allarme minaccia"),
    },
    { after = "statusText",
        E("cvar", "playerStatusText", "Player Value Text", "Spieler-Wertetext", "Valeurs du joueur", "Valores del jugador", "Значения игрока", "Valori giocatore"),
        E("cvar", "targetStatusText", "Target Value Text", "Ziel-Wertetext", "Valeurs de la cible", "Valores del objetivo", "Значения цели", "Valori bersaglio"),
        E("cvar", "petStatusText", "Pet Value Text", "Begleiter-Wertetext", "Valeurs du familier", "Valores de la mascota", "Значения питомца", "Valori famiglio"),
        E("cvar", "partyStatusText", "Party Value Text", "Gruppen-Wertetext", "Valeurs du groupe", "Valores del grupo", "Значения группы", "Valori gruppo"),
    },
    { after = "Sound_EnablePetBattleMusic",
        E("cvar", "Sound_EnableArmorFoleySoundForSelf", "Own Armor Sounds", "Eigene Rüstungsgeräusche", "Bruits d'armure (soi)", "Sonidos de armadura (propios)", "Звуки своей брони", "Suoni armatura (propri)"),
        E("cvar", "Sound_EnableArmorFoleySoundForOthers", "Others' Armor Sounds", "Rüstungsgeräusche anderer", "Bruits d'armure (autres)", "Sonidos de armadura (otros)", "Звуки чужой брони", "Suoni armatura (altri)"),
    },

    -- Classic unit frame details (border parts, icons, texts) -----------------
    { after = "MainMenuBarArtFrameBackground",
        E("texture", "PlayerFrameBackground", "Player Frame Background", "Spieler-Frame Hintergrund", "Fond du cadre du joueur", "Fondo del marco del jugador", "Фон фрейма игрока", "Sfondo riquadro giocatore"),
        E("texture", "TargetFrameBackground", "Target Frame Background", "Ziel-Frame Hintergrund", "Fond du cadre de cible", "Fondo del marco del objetivo", "Фон фрейма цели", "Sfondo riquadro bersaglio"),
        E("texture", "TargetFrameNameBackground", "Target Name Background", "Ziel-Namenshintergrund", "Fond du nom de la cible", "Fondo del nombre del objetivo", "Фон имени цели", "Sfondo nome bersaglio"),
        E("texture", "FocusFrameNameBackground", "Focus Name Background", "Fokus-Namenshintergrund", "Fond du nom du focus", "Fondo del nombre del foco", "Фон имени фокуса", "Sfondo nome focus"),
        E("texture", "TargetFrameTextureFramePVPIcon", "Target PvP Icon", "Ziel-PvP-Symbol", "Icône JcJ de la cible", "Icono JcJ del objetivo", "Значок PvP цели", "Icona PvP bersaglio"),
        E("texture", "TargetFrameTextureFrameLeaderIcon", "Target Leader Icon", "Ziel-Anführer-Symbol", "Icône de chef de la cible", "Icono de líder del objetivo", "Значок лидера цели", "Icona capogruppo bersaglio"),
        E("texture", "TargetFrameTextureFrameRaidTargetIcon", "Target Raid Marker", "Ziel-Schlachtzugsmarkierung", "Marqueur de raid de la cible", "Marcador de banda del objetivo", "Метка цели", "Segnalino raid bersaglio"),
        E("texture", "PlayerName", "Player Name Text", "Spielername", "Nom du joueur", "Nombre del jugador", "Имя игрока", "Nome giocatore"),
        E("texture", "PlayerLevelText", "Player Level Number", "Spielerstufe", "Niveau du joueur", "Nivel del jugador", "Уровень игрока", "Livello giocatore"),
        E("texture", "TargetFrameTextureFrameName", "Target Name Text", "Zielname", "Nom de la cible", "Nombre del objetivo", "Имя цели", "Nome bersaglio"),
        E("texture", "TargetFrameTextureFrameLevelText", "Target Level Number", "Zielstufe", "Niveau de la cible", "Nivel del objetivo", "Уровень цели", "Livello bersaglio"),
    },

    -- ===================================================================
    -- Third batch
    -- ===================================================================

    -- Action bars and status bars -------------------------------------------
    { after = "ReputationWatchBar",
        E("name", "SecondaryStatusTrackingBarContainer", "Second XP / Rep Bar", "Zweite EP-/Rufleiste", "Seconde barre XP / réput.", "Segunda barra XP / rep.", "Вторая полоса опыта / репутации", "Seconda barra XP / rep."),
        E("name", "ShapeshiftBarFrame", "Stance Bar (Classic)", "Haltungsleiste (Classic)", "Barre de postures (Classic)", "Barra de posturas (Classic)", "Панель стоек (Classic)", "Barra posizioni (Classic)"),
        E("name", "StanceBarFrame", "Stance Bar (TBC)", "Haltungsleiste (TBC)", "Barre de postures (TBC)", "Barra de posturas (TBC)", "Панель стоек (TBC)", "Barra posizioni (TBC)"),
        E("name", "PetActionBarFrame", "Pet Bar (Classic)", "Begleiterleiste (Classic)", "Barre du familier (Classic)", "Barra de mascota (Classic)", "Панель питомца (Classic)", "Barra famiglio (Classic)"),
        E("name", "MainMenuBarArtFrame", "Action Bar Art (Classic)", "Leistengrafik (Classic)", "Art de la barre (Classic)", "Arte de la barra (Classic)", "Оформление панели (Classic)", "Grafica barra (Classic)"),
    },

    -- Buffs ------------------------------------------------------------------
    { after = "TemporaryEnchantFrame",
        E("name", "BuffFrame.CollapseAndExpandButton", "Buff Collapse Button", "Buff-Einklapp-Knopf", "Bouton replier les effets", "Botón de plegar mejoras", "Кнопка сворачивания баффов", "Pulsante comprimi potenziamenti"),
        E("name", "ConsolidatedBuffs", "Consolidated Buffs (Classic)", "Gebündelte Buffs (Classic)", "Effets regroupés (Classic)", "Mejoras agrupadas (Classic)", "Сгруппированные баффы (Classic)", "Potenziamenti raggruppati (Classic)"),
    },

    -- Chat -------------------------------------------------------------------
    { after = "BNToastFrame",
        E("name", "ChatFrame1ButtonFrameBottomButton", "Chat Jump-to-Bottom Button", "Chat: Nach-unten-Knopf", "Bouton « aller en bas » du chat", "Botón de ir abajo del chat", "Кнопка «вниз» в чате", "Pulsante vai in fondo (chat)"),
    },
    { after = "chatBubblesParty",
        E("cvar", "colorChatNamesByClass", "Class-Colored Chat Names", "Klassenfarbene Chatnamen", "Noms du chat en couleur de classe", "Nombres del chat por clase", "Имена в чате цветом класса", "Nomi chat colorati per classe"),
        E("cvar", "chatMouseScroll", "Chat Mouse-Wheel Scroll", "Chat per Mausrad scrollen", "Défilement du chat à la molette", "Desplazar chat con la rueda", "Прокрутка чата колёсиком", "Scorrimento chat con rotellina"),
    },

    -- Unit frames: modern parts ------------------------------------------------
    { after = "PlayerFrameGroupIndicator",
        E("texture", "PlayerFrame.PlayerFrameContent.PlayerFrameContentContextual.PlayerPortraitCornerIcon", "Portrait Corner Icon", "Porträt-Eckensymbol", "Icône de coin du portrait", "Icono de esquina del retrato", "Значок в углу портрета", "Icona angolo ritratto"),
        E("name", "TargetFrame.TargetFrameContent.TargetFrameContentContextual.NumericalThreat", "Threat Number (Target)", "Bedrohungszahl (Ziel)", "Valeur de menace (cible)", "Número de amenaza (objetivo)", "Число угрозы (цель)", "Valore minaccia (bersaglio)"),
        E("texture", "TargetFrame.TargetFrameContent.TargetFrameContentContextual.RaidTargetIcon", "Target Raid Marker (Modern)", "Ziel-Markierung (modern)", "Marqueur de la cible (moderne)", "Marcador del objetivo (moderno)", "Метка цели (новый)", "Segnalino bersaglio (moderno)"),
        E("texture", "TargetFrame.TargetFrameContent.TargetFrameContentContextual.LeaderIcon", "Target Leader Icon (Modern)", "Ziel-Anführer-Symbol (modern)", "Icône de chef de la cible (moderne)", "Icono de líder del objetivo (moderno)", "Значок лидера цели (новый)", "Icona capogruppo bersaglio (moderno)"),
        E("texture", "TargetFrame.TargetFrameContent.TargetFrameContentContextual.PvpIcon", "Target PvP Icon (Modern)", "Ziel-PvP-Symbol (modern)", "Icône JcJ de la cible (moderne)", "Icono JcJ del objetivo (moderno)", "Значок PvP цели (новый)", "Icona PvP bersaglio (moderno)"),
    },

    -- Unit frames: Classic texts ---------------------------------------------------
    { after = "TargetFrameTextureFrameLevelText",
        E("texture", "PlayerPVPTimerText", "PvP Timer Text", "PvP-Timer-Text", "Texte du minuteur JcJ", "Texto del temporizador JcJ", "Таймер PvP", "Testo timer PvP"),
        E("texture", "PlayerFrameHealthBarText", "Player Health Text (Classic)", "Spieler-Lebenstext (Classic)", "Texte de vie du joueur (Classic)", "Texto de vida del jugador (Classic)", "Здоровье игрока, текст (Classic)", "Testo salute giocatore (Classic)"),
        E("texture", "PlayerFrameManaBarText", "Player Mana Text (Classic)", "Spieler-Manatext (Classic)", "Texte de mana du joueur (Classic)", "Texto de maná del jugador (Classic)", "Мана игрока, текст (Classic)", "Testo mana giocatore (Classic)"),
        E("texture", "TargetFrameTextureFrameHealthBarText", "Target Health Text (Classic)", "Ziel-Lebenstext (Classic)", "Texte de vie de la cible (Classic)", "Texto de vida del objetivo (Classic)", "Здоровье цели, текст (Classic)", "Testo salute bersaglio (Classic)"),
        E("texture", "TargetFrameTextureFrameManaBarText", "Target Mana Text (Classic)", "Ziel-Manatext (Classic)", "Texte de mana de la cible (Classic)", "Texto de maná del objetivo (Classic)", "Мана цели, текст (Classic)", "Testo mana bersaglio (Classic)"),
    },

    -- Tooltips (new section) ----------------------------------------------------------
    { after = "FramerateFrame",
        S("Tooltips", "Tooltips", "Infobulles", "Descripciones emergentes", "Подсказки", "Descrizioni comandi"),
        E("name", "GameTooltipStatusBar", "Tooltip Health Bar", "Tooltip-Lebensleiste", "Barre de vie de l'infobulle", "Barra de vida del tooltip", "Полоса здоровья в подсказке", "Barra salute nel tooltip"),
        E("cvar", "UberTooltips", "Detailed Tooltips", "Detaillierte Tooltips", "Infobulles détaillées", "Descripciones detalladas", "Подробные подсказки", "Descrizioni dettagliate"),
        E("cvar", "alwaysCompareItems", "Auto-Compare Gear Tooltips", "Ausrüstung automatisch vergleichen", "Comparer l'équipement auto.", "Comparar equipo automáticamente", "Автосравнение экипировки", "Confronta equipaggiamento auto."),
    },
}

---------------------------------------------------------------------------
-- Merge into the catalog (once, at load time; OnInitialize builds the index)
---------------------------------------------------------------------------
local function EntryKey(entry)
    return entry.name or entry.cvar or entry.texture or entry.group
end

local catalog = HA.FRAME_CATALOG

-- Never add something the catalog already has (by key)
local known = {}
for _, entry in ipairs(catalog) do
    local key = EntryKey(entry)
    if key then known[key] = true end
end

local function IndexOfKey(key)
    for i, entry in ipairs(catalog) do
        if EntryKey(entry) == key then return i end
    end
    return nil
end

for _, block in ipairs(ADDITIONS) do
    local at = IndexOfKey(block.after) or #catalog
    for _, entry in ipairs(block) do
        local key = EntryKey(entry)
        if entry.section or not known[key] then
            at = at + 1
            table.insert(catalog, at, entry)
            if key then known[key] = true end
        end
    end
end
