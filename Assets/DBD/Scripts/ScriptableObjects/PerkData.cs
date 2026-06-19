using UnityEngine;

[CreateAssetMenu(menuName = "Voidbound/Perk", fileName = "NewPerk")]
public class PerkData : ScriptableObject
{
    [Header("Identity")]
    public string perkName;
    [TextArea(3, 6)] public string description;
    public CharacterRole allowedRole;
    public Sprite icon;

    [Header("Tiers")]
    [TextArea(2, 4)] public string tier1Description;
    [TextArea(2, 4)] public string tier2Description;
    [TextArea(2, 4)] public string tier3Description;

    public bool CanEquip(CharacterRole role) => allowedRole == CharacterRole.Both || allowedRole == role;
}
