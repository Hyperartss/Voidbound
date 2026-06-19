using UnityEngine;

public enum CharacterRole { Killer, Survivor, Both, Spectator }

public abstract class CharacterData : ScriptableObject
{
    [Header("Identity")]
    public string characterName;
    [TextArea(2, 4)] public string description;
    public CharacterRole role;
    public int characterIndex;

    [Header("Visuals")]
    public GameObject characterPrefab;
    public Sprite portrait;
    public Sprite icon;

    [Header("Pricing")]
    public int bloodpointCost = 8000;
    public int shardCost = 9000;
    public bool isFree;
}
