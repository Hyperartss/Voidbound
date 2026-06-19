using System.Collections.Generic;
using UnityEngine;

[System.Serializable]
public class PlayerInventory
{
    [Header("Currencies")]
    public int bloodpoints;
    public int shards;

    [Header("Ownership")]
    public List<string> ownedKillers = new List<string>();
    public List<string> ownedSurvivors = new List<string>();
    public List<string> ownedItems = new List<string>();
    public List<string> ownedPerks = new List<string>();
    public List<string> ownedSkins = new List<string>();

    private const string SaveKey = "Voidbound_PlayerInventory";

    private static PlayerInventory _instance;
    public static PlayerInventory Instance
    {
        get
        {
            if (_instance == null)
            {
                _instance = Load();
                EnsureDefaults(_instance);
            }
            return _instance;
        }
    }

    private static void EnsureDefaults(PlayerInventory inv)
    {
        bool dirty = false;

        // Auto-own any character assets found in Resources
        foreach (var k in Resources.LoadAll<KillerData>("GameData"))
        {
            if (!inv.ownedKillers.Contains(k.characterName)) { inv.ownedKillers.Add(k.characterName); dirty = true; }
        }
        foreach (var s in Resources.LoadAll<SurvivorData>("GameData"))
        {
            if (!inv.ownedSurvivors.Contains(s.characterName)) { inv.ownedSurvivors.Add(s.characterName); dirty = true; }
        }
        foreach (var it in Resources.LoadAll<ItemData>("GameData"))
        {
            if (!inv.ownedItems.Contains(it.itemName)) { inv.ownedItems.Add(it.itemName); dirty = true; }
        }
        foreach (var p in Resources.LoadAll<PerkData>("GameData"))
        {
            if (!inv.ownedPerks.Contains(p.perkName)) { inv.ownedPerks.Add(p.perkName); dirty = true; }
        }
        foreach (var sk in Resources.LoadAll<SkinData>("GameData"))
        {
            if (!inv.ownedSkins.Contains(sk.skinName)) { inv.ownedSkins.Add(sk.skinName); dirty = true; }
        }

        // Legacy fallback names (for items not in Resources)
        if (!inv.ownedKillers.Contains("DefaultKiller")) { inv.ownedKillers.Add("DefaultKiller"); dirty = true; }
        if (!inv.ownedSurvivors.Contains("DefaultSurvivor")) { inv.ownedSurvivors.Add("DefaultSurvivor"); dirty = true; }
        if (!inv.ownedItems.Contains("Empty")) { inv.ownedItems.Add("Empty"); dirty = true; }
        if (!inv.ownedPerks.Contains("Empty")) { inv.ownedPerks.Add("Empty"); dirty = true; }
        if (!inv.ownedSkins.Contains("DefaultKiller_Skin")) { inv.ownedSkins.Add("DefaultKiller_Skin"); dirty = true; }
        if (!inv.ownedSkins.Contains("DefaultSurvivor_Skin")) { inv.ownedSkins.Add("DefaultSurvivor_Skin"); dirty = true; }
        if (inv.bloodpoints < 0) { inv.bloodpoints = 0; dirty = true; }
        if (inv.shards < 0) { inv.shards = 0; dirty = true; }
        if (dirty) inv.Save();
    }

    public bool HasItem(string itemName)
    {
        return ownedItems.Contains(itemName);
    }

    public bool CanAfford(int bpCost, int shardCost)
    {
        if (bloodpoints < bpCost) return false;
        if (shards > 0 && shards < shardCost) return false;
        return true;
    }

    public bool Spend(int bpCost, int shardCost)
    {
        if (!CanAfford(bpCost, shardCost)) return false;
        bloodpoints -= bpCost;
        shards -= shardCost;
        Save();
        return true;
    }

    public void AddCurrency(int bp, int sh)
    {
        bloodpoints += bp;
        shards += sh;
        Save();
    }

    public void UnlockItem(string itemName, string list)
    {
        switch (list)
        {
            case "Killer": if (!ownedKillers.Contains(itemName)) ownedKillers.Add(itemName); break;
            case "Survivor": if (!ownedSurvivors.Contains(itemName)) ownedSurvivors.Add(itemName); break;
            case "Item": if (!ownedItems.Contains(itemName)) ownedItems.Add(itemName); break;
            case "Perk": if (!ownedPerks.Contains(itemName)) ownedPerks.Add(itemName); break;
            case "Skin": if (!ownedSkins.Contains(itemName)) ownedSkins.Add(itemName); break;
        }
        Save();
    }

    public void Save()
    {
        string json = JsonUtility.ToJson(this, true);
        PlayerPrefs.SetString(SaveKey, json);
        PlayerPrefs.Save();
    }

    private static PlayerInventory Load()
    {
        if (PlayerPrefs.HasKey(SaveKey))
        {
            string json = PlayerPrefs.GetString(SaveKey);
            var inv = JsonUtility.FromJson<PlayerInventory>(json);
            if (inv != null) return inv;
        }
        return new PlayerInventory
        {
            bloodpoints = 50000,
            shards = 1000,
            ownedKillers = new List<string> { "DefaultKiller" },
            ownedSurvivors = new List<string> { "DefaultSurvivor" },
            ownedItems = new List<string> { "Empty" },
            ownedPerks = new List<string> { "Empty" },
            ownedSkins = new List<string> { "DefaultKiller_Skin", "DefaultSurvivor_Skin" }
        };
    }
}
