using UnityEditor;
using UnityEngine;

public static class DefaultDataGenerator
{
    [MenuItem("Voidbound/Generate Default Characters & Items")]
    static void GenerateDefaults()
    {
        string path = "Assets/DBD/Resources/GameData";
        System.IO.Directory.CreateDirectory(path);

        var carnageKiller = ScriptableObject.CreateInstance<KillerData>();
        carnageKiller.characterName = "Carnage";
        carnageKiller.description = "A brutal killer from another realm.";
        carnageKiller.role = CharacterRole.Killer;
        carnageKiller.characterIndex = 0;
        carnageKiller.moveSpeed = 5.2f;
        carnageKiller.attackRange = 2.5f;
        carnageKiller.attackCooldown = 3f;
        carnageKiller.bloodpointCost = 0;
        carnageKiller.isFree = true;
        AssetDatabase.CreateAsset(carnageKiller, $"{path}/Killer_Carnage.asset");

        var defaultSurvivor = ScriptableObject.CreateInstance<SurvivorData>();
        defaultSurvivor.characterName = "Void Survivor";
        defaultSurvivor.description = "A survivor who escaped the void.";
        defaultSurvivor.role = CharacterRole.Survivor;
        defaultSurvivor.characterIndex = 0;
        defaultSurvivor.walkSpeed = 4f;
        defaultSurvivor.sprintSpeed = 6f;
        defaultSurvivor.bloodpointCost = 0;
        defaultSurvivor.isFree = true;
        AssetDatabase.CreateAsset(defaultSurvivor, $"{path}/Survivor_Default.asset");

        var medkit = ScriptableObject.CreateInstance<ItemData>();
        medkit.itemName = "Med-Kit";
        medkit.description = "A basic medkit for healing yourself or others.";
        medkit.category = ItemCategory.Medkit;
        medkit.maxCharges = 24;
        medkit.bloodpointCost = 3000;
        AssetDatabase.CreateAsset(medkit, $"{path}/Item_Medkit.asset");

        var toolbox = ScriptableObject.CreateInstance<ItemData>();
        toolbox.itemName = "Toolbox";
        toolbox.description = "Repair generators faster with this toolbox.";
        toolbox.category = ItemCategory.Toolbox;
        toolbox.maxCharges = 16;
        toolbox.bloodpointCost = 3500;
        AssetDatabase.CreateAsset(toolbox, $"{path}/Item_Toolbox.asset");

        var flashlight = ScriptableObject.CreateInstance<ItemData>();
        flashlight.itemName = "Flashlight";
        flashlight.description = "Blind the killer with a bright beam.";
        flashlight.category = ItemCategory.Flashlight;
        flashlight.maxCharges = 12;
        flashlight.bloodpointCost = 2500;
        AssetDatabase.CreateAsset(flashlight, $"{path}/Item_Flashlight.asset");

        var carnageSkin = ScriptableObject.CreateInstance<SkinData>();
        carnageSkin.skinName = "DefaultKiller_Skin";
        carnageSkin.description = "The default Carnage appearance.";
        carnageSkin.bloodpointCost = 0;
        carnageSkin.isFree = true;
        AssetDatabase.CreateAsset(carnageSkin, $"{path}/Skin_Carnage_Default.asset");

        var survivorSkin = ScriptableObject.CreateInstance<SkinData>();
        survivorSkin.skinName = "DefaultSurvivor_Skin";
        survivorSkin.description = "The default Void Survivor appearance.";
        survivorSkin.bloodpointCost = 0;
        survivorSkin.isFree = true;
        AssetDatabase.CreateAsset(survivorSkin, $"{path}/Skin_Survivor_Default.asset");

        var perkIronWill = ScriptableObject.CreateInstance<PerkData>();
        perkIronWill.perkName = "Iron Will";
        perkIronWill.description = "Quieter pain grunts while injured.";
        perkIronWill.allowedRole = CharacterRole.Both;
        perkIronWill.tier1Description = "Reduce grunt volume by 50%.";
        perkIronWill.tier2Description = "Reduce grunt volume by 75%.";
        perkIronWill.tier3Description = "Reduce grunt volume by 100%.";
        AssetDatabase.CreateAsset(perkIronWill, $"{path}/Perk_IronWill.asset");

        var perkSprint = ScriptableObject.CreateInstance<PerkData>();
        perkSprint.perkName = "Sprint Burst";
        perkSprint.description = "Break into a sprint when injured.";
        perkSprint.allowedRole = CharacterRole.Survivor;
        perkSprint.tier1Description = "Sprint for 2 seconds.";
        perkSprint.tier2Description = "Sprint for 3 seconds.";
        perkSprint.tier3Description = "Sprint for 4 seconds.";
        AssetDatabase.CreateAsset(perkSprint, $"{path}/Perk_SprintBurst.asset");

        AssetDatabase.SaveAssets();
        AssetDatabase.Refresh();
        Debug.Log("[Voidbound] Default characters and items generated!");
    }
}
