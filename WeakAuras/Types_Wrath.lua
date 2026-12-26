if not WeakAuras.IsLibsOK() then return end
---@type string
local AddonName = ...
---@class Private
local Private = select(2, ...)

---@class WeakAuras
local WeakAuras = WeakAuras;
local L = WeakAuras.L;

local encounter_list = ""
function Private.InitializeEncounterAndZoneLists()
  if encounter_list ~= "" then
    return
  end
  local raids = {
    {
      L["Molten Core"],
      {
        { L["Lucifron"], 663 },
        { L["Magmadar"], 664 },
        { L["Gehennas"], 665 },
        { L["Garr"], 666 },
        { L["Shazzrah"], 667 },
        { L["Baron Geddon"], 668 },
        { L["Sulfuron Harbinger"], 669 },
        { L["Golemagg the Incinerator"], 670 },
        { L["Majordomo Executus"], 671 },
        { L["Ragnaros"], 672 },
      }
    },
    {
      L["Coilfang: Serpentshrine Cavern"],
      {
        { L["Hydross the Unstable"], 623 },
        { L["The Lurker Below"], 624 },
        { L["Leotheras the Blind"], 625 },
        { L["Fathom-Lord Karathress"], 626 },
        { L["Morogrim Tidewalker"], 627 },
        { L["Lady Vashj"], 628 },
      }
    },
    {
      L["Tempest Keep"],
      {
        { L["Al'ar"], 730 },
        { L["Void Reaver"], 731 },
        { L["High Astromancer Solarian"], 732 },
        { L["Kael'thas Sunstrider"], 733 },
      }
    },
    {
      L["Naxxramas"],
      {
        -- The Arachnid Quarter
        { L["Anub'Rekhan"], 1107 },
        { L["Grand Widow Faerlina"], 1110 },
        { L["Maexxna"], 1116 },
        -- The Plague Quarter
        { L["Noth the Plaguebringer"], 1117 },
        { L["Heigan the Unclean"], 1112 },
        { L["Loatheb"], 1115 },
        -- The Military Quarter
        { L["Instructor Razuvious"], 1113 },
        { L["Gothik the Harvester"], 1109 },
        { L["The Four Horsemen"], 1121 },
        -- The Construct Quarter
        { L["Patchwerk"], 1118 },
        { L["Grobbulus"], 1111 },
        { L["Gluth"], 1108 },
        { L["Thaddius"], 1120 },
        -- Frostwyrm Lair
        { L["Sapphiron"], 1119 },
        { L["Kel'Thuzad"], 1114 },
      }
    },
    {
      L["The Obsidian Sanctum"],
      {
        { L["Tenebron"], 736 },
        { L["Shadron"], 738 },
        { L["Vesperon"], 740 },
        { L["Sartharion"], 742 },
      }
    },
    {
      L["The Eye of Eternity"],
      {
        { L["Malygos"], 734 },
      }
    },
    {
      L["Zul'Gurub"],
      {
        { L["High Priest Venoxis"], 784 },
        { L["High Priestess Jeklik"], 785 },
        { L["High Priestess Mar'li"], 786 },
        { L["Bloodlord Mandokir"], 787 },
        { L["Edge of Madness"], 788 },
        { L["High Priest Thekal"], 789 },
        { L["Gahz'ranka"], 790 },
        { L["High Priestess Arlokk"], 791 },
        { L["Jin'do the Hexxer"], 792 },
        { L["Hakkar"], 793 }
      }
    },
    {
      L["Trial of the Crusader"],
      {
        { L["Northrend Beasts"], 629 },
        { L["Lord Jaraxxus"], 633 },
        { L["Faction Champions"], 637 },
        { L["Val'kyr Twins"], 641 },
        { L["Anub'arak"], 645 },
      }
    },
    {
      L["Zul'Aman"],
      {
        { L["Akil'zon"], 1189 },
        { L["Nalorakk"], 1190 },
        { L["Jan'alai"], 1191 },
        { L["Halazzi"], 1192 },
        { L["Hex Lord Malacrass"], 1193 },
        { L["Zul'jin"], 1194 },
      }
    },
    {
      L["The Sunwell Plateau"],
      {
        { L["Kalecgos"], 724 },
        { L["Brutallus"], 725 },
        { L["Felmyst"], 726 },
        { L["Eredar Twins"], 727 },
        { L["M'uru"], 728 },
        { L["Kil'jaeden"], 729 },
      }
    },
    -- Phase 6
    --[[
    {
      L["Ulduar"],
      {
        -- The Siege of Ulduar
        { L["Flame Leviathan"], 744 },
        { L["Ignis the Furnace Master"], 745 },
        { L["Razorscale"], 746 },
        { L["XT-002 Deconstructor"], 747 },
        -- The Antechamber of Ulduar
        { L["The Iron Council"], 748 },
        { L["Kologarn"], 749 },
        { L["Auriaya"], 750 },
        -- The Keepers of Ulduar
        { L["Hodir"], 751 },
        { L["Thorim"], 752 },
        { L["Freya"], 753 },
        { L["Mimiron"], 754 },
        -- The Descent into Madness
        { L["General Vezax"], 755 },
        { L["Yogg-Saron"], 756 },
        -- Celestial Planetarium
        { L["Algalon the Observer"], 757 },
      }
    },
    ]]
    -- Phase 7
    --[[
    {
      L["Karazhan"],
      {
        { L["Attumen the Huntsman"], 652 },
        { L["Moroes"], 653 },
        { L["Maiden of Virtue"], 654 },
        { L["Opera Hall"], 655 },
        { L["The Curator"], 656 },
        { L["Terestian Illhoof"], 657 },
        { L["Shade of Aran"], 658 },
        { L["Netherspite"], 659 },
        { L["Chess Event"], 660 },
        { L["Prince Malchezaar"], 661 },
        { L["Nightbane"], 662 },
      }
    },
    {
      L["Gruul's Lair"],
      {
        { L["High King Maulgar"], 649 },
        { L["Gruul the Dragonkiller"], 650 },
      }
    },
    {
      L["Magtheridon's Lair"],
      {
        { L["Magtheridon"], 651 },
      }
    },
    ]]
    -- Phase 8
    --[[
    {
      L["Blackwing Lair"],
      {
        { L["Razorgore the Untamed"], 610 },
        { L["Vaelastrasz the Corrupt"], 611 },
        { L["Broodlord Lashlayer"], 612 },
        { L["Firemaw"], 613 },
        { L["Ebonroc"], 614 },
        { L["Flamegor"], 615 },
        { L["Chromaggus"], 616 },
        { L["Nefarian"], 617 },
      }
    },
    ]]
    -- Phase 9
    --[[
    {
      L["Ruins of Ahn'Qiraj"],
      {
        { L["Kurinnaxx"], 718 },
        { L["General Rajaxx"], 719 },
        { L["Moam"], 720 },
        { L["Buru the Gorger"], 721 },
        { L["Ayamiss the Hunter"], 722 },
        { L["Ossirian the Unscarred"], 723 },
      }
    },
    {
      L["Ahn'Qiraj"],
      {
        { L["The Prophet Skeram"], 709 },
        { L["Silithid Royalty"], 710 },
        { L["Battleguard Sartura"], 711 },
        { L["Fankriss the Unyielding"], 712 },
        { L["Viscidus"], 713 },
        { L["Princess Huhuran"], 714 },
        { L["Twin Emperors"], 715 },
        { L["Ouro"], 716 },
        { L["C'thun"], 717 },
      }
    },
    ]]
    -- Phase 10
    --[[
    {
      L["Icecrown Citadel"],
      {
        -- The Lower Spire
        { L["Lord Marrowgar"], 845 },
        { L["Lady Deathwhisper"], 846 },
        { L["Icecrown Gunship Battle"], 847 },
        { L["Deathbringer Saurfang"], 848 },
        -- The Plagueworks
        { L["Festergut"], 849 },
        { L["Rotface"], 850 },
        { L["Professor Putricide"], 851 },
        -- The Crimson Hall
        { L["Blood Council"], 852 },
        { L["Queen Lana'thel"], 853 },
        -- The Frostwing Halls
        { L["Valithria Dreamwalker"], 854 },
        { L["Sindragosa"], 855 },
        -- The Frozen Throne
        { L["The Lich King"], 856 },
      }
    },
    {
      L["The Ruby Sanctum"],
      {
        { L["Baltharus the Warborn"], 890 },
        { L["Saviana Ragefire"], 891 },
        { L["General Zarithrian"], 893 },
        { L["Halion"], 887 },
      }
    },
    ]]
    -- Phase 11
    --[[
    {
      L["The Battle for Mount Hyjal"],
      {
        { L["Rage Winterchill"], 618 },
        { L["Anetheron"], 619 },
        { L["Kaz'rogal"], 620 },
        { L["Azgalor"], 621 },
        { L["Archimonde"], 622 },
      }
    },
    {
      L["Black Temple"],
      {
        { L["High Warlord Naj'entus"], 601 },
        { L["Supremus"], 602 },
        { L["Shade of Akama"], 603 },
        { L["Teron Gorefiend"], 604 },
        { L["Gurtogg Bloodboil"], 605 },
        { L["Reliquary of Souls"], 606 },
        { L["Mother Shahraz"], 607 },
        { L["The Illidari Council"], 608 },
        { L["Illidan Stormrage"], 609 },
      }
    },
    ]]
    {
      L["Vault of Archavon"],
      {
        { L["Archavon the Stone Watcher"], 772 },
        { L["Emalon the Storm Watcher"], 774 },
        { L["Koralon the Flame Watcher"], 776 },
        { L["Toravon the Ice Watcher"], 885 },
      }
    },
    {
      L["World Bosses"],
      {
        { L["Azuregos"], 3440 },
        { L["Lord Kazzak"], 3437 },
        { L["Doomwalker"], 3443 },
        { L["Doom Lord Kazzak"], 3444 },
      }
    },
  }
  for _, raid in ipairs(raids) do
    encounter_list = ("%s|cffffd200%s|r\n"):format(encounter_list, raid[1])
    for _, boss in ipairs(raid[2]) do
      encounter_list = ("%s%s: %d\n"):format(encounter_list, boss[1], boss[2])
    end
    encounter_list = encounter_list .. "\n"
  end

  encounter_list = encounter_list:sub(1, -3) .. "\n\n" .. L["Supports multiple entries, separated by commas\n"]
end

function Private.get_encounters_list()
  return encounter_list
end

function Private.get_zoneId_list()
  return ""
end
