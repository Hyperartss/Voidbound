using UnityEngine;

[CreateAssetMenu(menuName = "Voidbound/Skin", fileName = "NewSkin")]
public class SkinData : ScriptableObject
{
    [Header("Identity")]
    public string skinName;
    [TextArea(2, 4)] public string description;
    public Sprite icon;
    public Sprite portrait;

    [Header("Target")]
    public CharacterData character;
    public bool isDefault;

    [Header("Visual Replacement")]
    public GameObject skinPrefab;
    public Material[] skinMaterials;

    [Header("Pricing")]
    public int bloodpointCost = 6000;
    public int shardCost = 4000;
    public bool isFree;
}
