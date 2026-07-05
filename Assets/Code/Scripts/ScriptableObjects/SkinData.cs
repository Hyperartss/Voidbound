using UnityEngine;

[CreateAssetMenu(menuName = "Voidbound/Skin", fileName = "NewSkin")]
public class SkinData : ScriptableObject
{
    [Header("Identity")]
    [Tooltip("Display name of this skin")]
    public string skinName;
    [Tooltip("Flavor text describing the skin"), TextArea(2, 4)]
    public string description;
    [Tooltip("Small icon shown in store / inventory")]
    public Sprite icon;
    [Tooltip("Large portrait shown in loadout / character select")]
    public Sprite portrait;

    [Header("Target")]
    [Tooltip("Which character this skin is for")]
    public CharacterData character;
    [Tooltip("If true, this is the default appearance and cannot be removed")]
    public bool isDefault;

    [Header("Visual Replacement")]
    [Tooltip("Replaces the character's entire prefab when equipped")]
    public GameObject skinPrefab;
    [Tooltip("Overrides specific materials on the character mesh")]
    public Material[] skinMaterials;

    [Header("Pricing")]
    [Tooltip("Bloodpoint cost in the in-game store")]
    public int bloodpointCost = 6000;
    [Tooltip("Shard (premium currency) cost")]
    public int shardCost = 4000;
    [Tooltip("If true, all players automatically own this skin")]
    public bool isFree;
}
