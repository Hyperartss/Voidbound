using UnityEngine;

[CreateAssetMenu(menuName = "Voidbound/Perk", fileName = "NewPerk")]
public class PerkData : ScriptableObject
{
    [Header("Identity")]
    [Tooltip("Display name of the perk")]
    public string perkName;
    [Tooltip("Short description of what the perk does overall"), TextArea(3, 6)]
    public string description;
    [Tooltip("Which roles can use this perk (Killer, Survivor, or Both)")]
    public CharacterRole allowedRole;
    [Tooltip("Icon displayed in the perk grid and loadout")]
    public Sprite icon;

    [Header("Tiers")]
    [Tooltip("Effect at Tier 1 (unlock at level 1)"), TextArea(2, 4)]
    public string tier1Description;
    [Tooltip("Effect at Tier 2 (unlock at level 2)"), TextArea(2, 4)]
    public string tier2Description;
    [Tooltip("Effect at Tier 3 (unlock at level 3)"), TextArea(2, 4)]
    public string tier3Description;

    public bool CanEquip(CharacterRole role) => allowedRole == CharacterRole.Both || allowedRole == role;
}
