using UnityEngine;

public enum ItemCategory { Medkit, Toolbox, Flashlight, Map, Key, Flashbang }

[CreateAssetMenu(menuName = "Voidbound/Item", fileName = "NewItem")]
public class ItemData : ScriptableObject
{
    [Header("Identity")]
    [Tooltip("Display name shown in store and loadout")]
    public string itemName;
    [Tooltip("Flavor text describing what this item does"), TextArea(2, 4)]
    public string description;
    [Tooltip("Category determines how the item behaves (Medkit heals, Toolbox repairs, etc.)")]
    public ItemCategory category;
    [Tooltip("Icon displayed in store and inventory")]
    public Sprite icon;
    [Tooltip("In-world pickup prefab (must have a NetworkObject)")]
    public GameObject worldPrefab;

    [Header("Rarity")]
    [Tooltip("Higher tier = rarer = better stats (0=common, 1=uncommon, 2=rare, etc.)")]
    public int rarityTier;

    [Header("Usage")]
    [Tooltip("Total charges — each use consumes 1 or more charges")]
    public int maxCharges = 20;

    [Header("Pricing")]
    [Tooltip("Bloodpoint cost in the in-game store")]
    public int bloodpointCost = 3000;
    [Tooltip("Shard (premium currency) cost")]
    public int shardCost = 2000;
    [Tooltip("If true, all players automatically own this item")]
    public bool isFree;
}
