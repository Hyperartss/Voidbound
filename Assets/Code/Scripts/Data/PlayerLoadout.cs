using UnityEngine;

[System.Serializable]
public struct LoadoutSlot
{
    public string characterName;
    public string skinName;
    public string itemName;
    public string[] perkNames;

    public bool IsValid => !string.IsNullOrEmpty(characterName);
}

[System.Serializable]
public class PlayerLoadout
{
    public LoadoutSlot killerLoadout;
    public LoadoutSlot survivorLoadout;

    private const string SaveKey = "Voidbound_PlayerLoadout";

    private static PlayerLoadout _instance;
    public static PlayerLoadout Instance
    {
        get
        {
            if (_instance == null)
            {
                _instance = Load();
                if (_instance == null) _instance = GetDefault();
            }
            return _instance;
        }
    }

    private static PlayerLoadout GetDefault()
    {
        return new PlayerLoadout
        {
            killerLoadout = new LoadoutSlot
            {
                characterName = "",
                skinName = "",
                itemName = "",
                perkNames = new string[] { "", "", "", "" }
            },
            survivorLoadout = new LoadoutSlot
            {
                characterName = "",
                skinName = "",
                itemName = "",
                perkNames = new string[] { "", "", "", "" }
            }
        };
    }

    public LoadoutSlot GetLoadout(CharacterRole role)
    {
        return role == CharacterRole.Killer ? killerLoadout : survivorLoadout;
    }

    public void SetLoadout(CharacterRole role, LoadoutSlot slot)
    {
        if (role == CharacterRole.Killer) killerLoadout = slot;
        else survivorLoadout = slot;
        Save();
    }

    public void Save()
    {
        string json = JsonUtility.ToJson(this, true);
        PlayerPrefs.SetString(SaveKey, json);
        PlayerPrefs.Save();
    }

    private static PlayerLoadout Load()
    {
        if (PlayerPrefs.HasKey(SaveKey))
        {
            string json = PlayerPrefs.GetString(SaveKey);
            var loadout = JsonUtility.FromJson<PlayerLoadout>(json);
            if (loadout != null) return loadout;
        }
        return null;
    }

    public void EquipItem(CharacterRole role, string itemName)
    {
        var slot = GetLoadout(role);
        slot.itemName = itemName;
        SetLoadout(role, slot);
    }

    public void EquipSkin(CharacterRole role, string skinName)
    {
        var slot = GetLoadout(role);
        slot.skinName = skinName;
        SetLoadout(role, slot);
    }

    public void EquipPerk(CharacterRole role, int perkIndex, string perkName)
    {
        var slot = GetLoadout(role);
        if (perkIndex >= 0 && perkIndex < slot.perkNames.Length)
        {
            slot.perkNames[perkIndex] = perkName;
            SetLoadout(role, slot);
        }
    }

    public void EquipCharacter(CharacterRole role, string characterName)
    {
        var slot = GetLoadout(role);
        slot.characterName = characterName;
        SetLoadout(role, slot);
    }
}
