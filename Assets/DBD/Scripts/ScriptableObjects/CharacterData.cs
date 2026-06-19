using UnityEngine;

public enum CharacterRole { Killer, Survivor, Both, Spectator }

public abstract class CharacterData : ScriptableObject
{
    [Header("Identity")]
    [Tooltip("Display name shown in lobby and scoreboard")]
    public string characterName;
    [Tooltip("Lore/flavor text describing this character"), TextArea(2, 4)]
    public string description;
    [Tooltip("Killer or Survivor — determines which side this character fights for")]
    public CharacterRole role;
    [Tooltip("Index used for spawn/network syncing. 0 = first slot")]
    public int characterIndex;

    [Header("Visuals")]
    [Tooltip("In-world prefab spawned during the match (must have NetworkObject)")]
    public GameObject characterPrefab;
    [Tooltip("Large portrait shown in Character Select and loadout display")]
    public Sprite portrait;
    [Tooltip("Small icon used in UI cards and inventory lists")]
    public Sprite icon;

    [Header("Pricing")]
    [Tooltip("Bloodpoint cost in the in-game store. 0 = free")]
    public int bloodpointCost = 8000;
    [Tooltip("Shard (premium currency) cost in the store. 0 = free")]
    public int shardCost = 9000;
    [Tooltip("If true, this character is automatically owned by all players")]
    public bool isFree;
}
