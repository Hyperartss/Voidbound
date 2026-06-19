using UnityEngine;

public enum ItemCategory { Medkit, Toolbox, Flashlight, Map, Key, Flashbang }

[CreateAssetMenu(menuName = "Voidbound/Item", fileName = "NewItem")]
public class ItemData : ScriptableObject
{
    [Header("Identity")]
    public string itemName;
    [TextArea(2, 4)] public string description;
    public ItemCategory category;
    public Sprite icon;
    public GameObject worldPrefab;

    [Header("Rarity")]
    public int rarityTier;

    [Header("Usage")]
    public int maxCharges = 20;

    [Header("Pricing")]
    public int bloodpointCost = 3000;
    public int shardCost = 2000;
    public bool isFree;
}
