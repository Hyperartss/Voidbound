using UnityEditor;
using UnityEngine;

public class VoidboundAssetCreator : EditorWindow
{
    private enum AssetType { Killer, Survivor, Item, Perk, Skin }
    private AssetType _selectedType = AssetType.Killer;

    private string _name = "";
    private string _desc = "";
    private int _bpCost = 8000;
    private int _shardCost = 9000;
    private bool _isFree;
    private GameObject _prefab;
    private Sprite _icon;
    private Sprite _portrait;

    private float _moveSpeed = 5.2f;
    private float _carrySpeedMult = 0.75f;
    private float _terrorRadius = 32f;
    private float _attackRange = 2.5f;
    private float _attackAngle = 70f;
    private float _attackCooldown = 3f;
    private float _hookRange = 3.5f;
    private Vector3 _camPos = new Vector3(0f, 1.75f, 0.1f);
    private float _fov = 90f;
    private string _powerName = "";
    private string _powerDesc = "";
    private float _powerCooldown;

    private float _walkSpeed = 4f;
    private float _sprintSpeed = 6f;
    private float _crouchSpeed = 2f;
    private float _injuredMult = 0.85f;
    private float _repairMult = 1f;
    private float _healMult = 1f;
    private float _unhookMult = 1f;
    private AudioClip _hurtSound;
    private AudioClip _sacSound;

    private ItemCategory _itemCategory;
    private int _rarityTier;
    private int _maxCharges = 20;
    private GameObject _worldPrefab;

    private CharacterRole _perkAllowedRole = CharacterRole.Both;
    private string _t1Desc = "";
    private string _t2Desc = "";
    private string _t3Desc = "";

    private CharacterData _skinCharacter;
    private bool _isDefaultSkin;
    private GameObject _skinPrefab;
    private Material[] _skinMaterials;

    [MenuItem("Voidbound/Asset Creator", priority = 100)]
    public static void OpenWindow()
    {
        var w = GetWindow<VoidboundAssetCreator>(true, "Voidbound Asset Creator");
        w.minSize = new Vector2(450, 500);
    }

    void OnGUI()
    {
        DrawTabs();
        EditorGUILayout.Space(10);
        EditorGUILayout.BeginVertical(GUI.skin.box);
        DrawCommonFields();
        EditorGUILayout.Space(6);
        DrawTypeSpecificFields();
        EditorGUILayout.EndVertical();
        EditorGUILayout.Space(10);
        DrawCreateButton();
    }

    void DrawTabs()
    {
        EditorGUILayout.Space(4);
        EditorGUILayout.BeginHorizontal();
        foreach (AssetType t in System.Enum.GetValues(typeof(AssetType)))
        {
            bool selected = _selectedType == t;
            if (GUILayout.Toggle(selected, ObjectNames.NicifyVariableName(t.ToString()), GUI.skin.button, GUILayout.ExpandWidth(true)))
                _selectedType = t;
        }
        EditorGUILayout.EndHorizontal();
    }

    void DrawCommonFields()
    {
        EditorGUILayout.LabelField("General", EditorStyles.boldLabel);
        _name = EditorGUILayout.TextField("Name", _name);
        _desc = EditorGUILayout.TextField("Description", _desc);
        if (_selectedType != AssetType.Perk)
        {
            _bpCost = EditorGUILayout.IntField("Bloodpoint Cost", _bpCost);
            _shardCost = EditorGUILayout.IntField("Shard Cost", _shardCost);
            _isFree = EditorGUILayout.Toggle("Is Free", _isFree);
        }
        if (_selectedType is AssetType.Killer or AssetType.Survivor)
        {
            _prefab = (GameObject)EditorGUILayout.ObjectField("Character Prefab", _prefab, typeof(GameObject), false);
            _portrait = (Sprite)EditorGUILayout.ObjectField("Portrait", _portrait, typeof(Sprite), false);
        }
        _icon = (Sprite)EditorGUILayout.ObjectField("Icon", _icon, typeof(Sprite), false);
    }

    void DrawTypeSpecificFields()
    {
        EditorGUILayout.Space(4);
        EditorGUILayout.LabelField(ObjectNames.NicifyVariableName(_selectedType.ToString()) + " Settings", EditorStyles.boldLabel);

        switch (_selectedType)
        {
            case AssetType.Killer: DrawKillerFields(); break;
            case AssetType.Survivor: DrawSurvivorFields(); break;
            case AssetType.Item: DrawItemFields(); break;
            case AssetType.Perk: DrawPerkFields(); break;
            case AssetType.Skin: DrawSkinFields(); break;
        }
    }

    void DrawKillerFields()
    {
        _moveSpeed = EditorGUILayout.FloatField("Move Speed", _moveSpeed);
        _carrySpeedMult = EditorGUILayout.FloatField("Carry Speed Multiplier", _carrySpeedMult);
        _terrorRadius = EditorGUILayout.FloatField("Terror Radius", _terrorRadius);
        _attackRange = EditorGUILayout.FloatField("Attack Range", _attackRange);
        _attackAngle = EditorGUILayout.FloatField("Attack Angle", _attackAngle);
        _attackCooldown = EditorGUILayout.FloatField("Attack Cooldown", _attackCooldown);
        _hookRange = EditorGUILayout.FloatField("Hook Range", _hookRange);
        _camPos = EditorGUILayout.Vector3Field("Camera Position", _camPos);
        _fov = EditorGUILayout.FloatField("Field of View", _fov);
        _powerName = EditorGUILayout.TextField("Power Name", _powerName);
        _powerDesc = EditorGUILayout.TextField("Power Description", _powerDesc);
        _powerCooldown = EditorGUILayout.FloatField("Power Cooldown", _powerCooldown);
    }

    void DrawSurvivorFields()
    {
        _walkSpeed = EditorGUILayout.FloatField("Walk Speed", _walkSpeed);
        _sprintSpeed = EditorGUILayout.FloatField("Sprint Speed", _sprintSpeed);
        _crouchSpeed = EditorGUILayout.FloatField("Crouch Speed", _crouchSpeed);
        _injuredMult = EditorGUILayout.FloatField("Injured Speed Multiplier", _injuredMult);
        _repairMult = EditorGUILayout.Slider("Repair Speed", _repairMult, 0.5f, 2f);
        _healMult = EditorGUILayout.Slider("Heal Speed", _healMult, 0.5f, 2f);
        _unhookMult = EditorGUILayout.Slider("Unhook Speed", _unhookMult, 0.5f, 2f);
        _hurtSound = (AudioClip)EditorGUILayout.ObjectField("Hurt Sound", _hurtSound, typeof(AudioClip), false);
        _sacSound = (AudioClip)EditorGUILayout.ObjectField("Sacrifice Sound", _sacSound, typeof(AudioClip), false);
    }

    void DrawItemFields()
    {
        _itemCategory = (ItemCategory)EditorGUILayout.EnumPopup("Category", _itemCategory);
        _rarityTier = EditorGUILayout.IntField("Rarity Tier", _rarityTier);
        _maxCharges = EditorGUILayout.IntField("Max Charges", _maxCharges);
        _worldPrefab = (GameObject)EditorGUILayout.ObjectField("World Prefab", _worldPrefab, typeof(GameObject), false);
    }

    void DrawPerkFields()
    {
        _perkAllowedRole = (CharacterRole)EditorGUILayout.EnumPopup("Allowed Role", _perkAllowedRole);
        _t1Desc = EditorGUILayout.TextField("Tier 1 Description", _t1Desc);
        _t2Desc = EditorGUILayout.TextField("Tier 2 Description", _t2Desc);
        _t3Desc = EditorGUILayout.TextField("Tier 3 Description", _t3Desc);
    }

    void DrawSkinFields()
    {
        _skinCharacter = (CharacterData)EditorGUILayout.ObjectField("Character", _skinCharacter, typeof(CharacterData), false);
        _isDefaultSkin = EditorGUILayout.Toggle("Is Default", _isDefaultSkin);
        _skinPrefab = (GameObject)EditorGUILayout.ObjectField("Skin Prefab", _skinPrefab, typeof(GameObject), false);

        EditorGUILayout.LabelField("Skin Materials", EditorStyles.boldLabel);
        EditorGUILayout.BeginHorizontal();
        int count = EditorGUILayout.IntField("Count", _skinMaterials?.Length ?? 0);
        if (count != (_skinMaterials?.Length ?? 0))
            System.Array.Resize(ref _skinMaterials, count);
        EditorGUILayout.EndHorizontal();
        if (_skinMaterials != null)
        {
            for (int i = 0; i < _skinMaterials.Length; i++)
                _skinMaterials[i] = (Material)EditorGUILayout.ObjectField($"  Material {i}", _skinMaterials[i], typeof(Material), false);
        }
    }

    void DrawCreateButton()
    {
        bool canCreate = !string.IsNullOrWhiteSpace(_name);
        EditorGUI.BeginDisabledGroup(!canCreate);
        if (GUILayout.Button($"Create {ObjectNames.NicifyVariableName(_selectedType.ToString())}", GUILayout.Height(36)))
            CreateAsset();
        EditorGUI.EndDisabledGroup();
        if (!canCreate)
            EditorGUILayout.HelpBox("Enter a Name to create this asset.", MessageType.Info);
    }

    void CreateAsset()
    {
        string dir = "Assets/DBD/Resources/GameData";
        System.IO.Directory.CreateDirectory(dir);

        ScriptableObject asset = CreateInstanceForType();
        if (asset == null) return;

        string safeName = _name.Replace(" ", "_").Replace("/", "_");
        string prefix = _selectedType.ToString();
        string path = AssetDatabase.GenerateUniqueAssetPath($"{dir}/{prefix}_{safeName}.asset");

        AssetDatabase.CreateAsset(asset, path);
        AssetDatabase.SaveAssets();
        AssetDatabase.Refresh();
        EditorUtility.FocusProjectWindow();
        Selection.activeObject = asset;

        Debug.Log($"[Voidbound] Created {_selectedType}: {_name} at {path}");

        ResetFields();
    }

    ScriptableObject CreateInstanceForType()
    {
        switch (_selectedType)
        {
            case AssetType.Killer:
            {
                var k = ScriptableObject.CreateInstance<KillerData>();
                k.characterName = _name; k.description = _desc;
                k.role = CharacterRole.Killer; k.characterPrefab = _prefab;
                k.portrait = _portrait; k.icon = _icon;
                k.bloodpointCost = _isFree ? 0 : _bpCost; k.shardCost = _isFree ? 0 : _shardCost; k.isFree = _isFree;
                k.moveSpeed = _moveSpeed; k.carrySpeedMultiplier = _carrySpeedMult;
                k.terrorRadius = _terrorRadius; k.attackRange = _attackRange;
                k.attackAngle = _attackAngle; k.attackCooldown = _attackCooldown;
                k.hookRange = _hookRange; k.cameraPosition = _camPos;
                k.fieldOfView = _fov; k.powerName = _powerName;
                k.powerDescription = _powerDesc; k.powerCooldown = _powerCooldown;
                return k;
            }
            case AssetType.Survivor:
            {
                var s = ScriptableObject.CreateInstance<SurvivorData>();
                s.characterName = _name; s.description = _desc;
                s.role = CharacterRole.Survivor; s.characterPrefab = _prefab;
                s.portrait = _portrait; s.icon = _icon;
                s.bloodpointCost = _isFree ? 0 : _bpCost; s.shardCost = _isFree ? 0 : _shardCost; s.isFree = _isFree;
                s.walkSpeed = _walkSpeed; s.sprintSpeed = _sprintSpeed;
                s.crouchSpeed = _crouchSpeed; s.injuredSpeedMultiplier = _injuredMult;
                s.repairSpeedMultiplier = _repairMult; s.healSpeedMultiplier = _healMult;
                s.unhookSpeedMultiplier = _unhookMult; s.hurtSound = _hurtSound;
                s.sacrificeSound = _sacSound;
                return s;
            }
            case AssetType.Item:
            {
                var it = ScriptableObject.CreateInstance<ItemData>();
                it.itemName = _name; it.description = _desc; it.icon = _icon;
                it.category = _itemCategory; it.rarityTier = _rarityTier;
                it.maxCharges = _maxCharges; it.bloodpointCost = _isFree ? 0 : _bpCost;
                it.shardCost = _isFree ? 0 : _shardCost; it.isFree = _isFree;
                it.worldPrefab = _worldPrefab;
                return it;
            }
            case AssetType.Perk:
            {
                var p = ScriptableObject.CreateInstance<PerkData>();
                p.perkName = _name; p.description = _desc; p.icon = _icon;
                p.allowedRole = _perkAllowedRole;
                p.tier1Description = _t1Desc; p.tier2Description = _t2Desc; p.tier3Description = _t3Desc;
                return p;
            }
            case AssetType.Skin:
            {
                var sk = ScriptableObject.CreateInstance<SkinData>();
                sk.skinName = _name; sk.description = _desc; sk.icon = _icon;
                sk.portrait = _portrait; sk.character = _skinCharacter;
                sk.isDefault = _isDefaultSkin; sk.skinPrefab = _skinPrefab;
                sk.skinMaterials = _skinMaterials != null ? (Material[])_skinMaterials.Clone() : null;
                sk.bloodpointCost = _isFree ? 0 : _bpCost; sk.shardCost = _isFree ? 0 : _shardCost; sk.isFree = _isFree;
                return sk;
            }
        }
        return null;
    }

    void ResetFields()
    {
        _name = ""; _desc = ""; _bpCost = 8000; _shardCost = 9000; _isFree = false;
        _prefab = null; _icon = null; _portrait = null;
        _moveSpeed = 5.2f; _carrySpeedMult = 0.75f; _terrorRadius = 32f;
        _attackRange = 2.5f; _attackAngle = 70f; _attackCooldown = 3f; _hookRange = 3.5f;
        _camPos = new Vector3(0f, 1.75f, 0.1f); _fov = 90f;
        _powerName = ""; _powerDesc = ""; _powerCooldown = 0f;
        _walkSpeed = 4f; _sprintSpeed = 6f; _crouchSpeed = 2f; _injuredMult = 0.85f;
        _repairMult = 1f; _healMult = 1f; _unhookMult = 1f;
        _hurtSound = null; _sacSound = null;
        _itemCategory = 0; _rarityTier = 0; _maxCharges = 20; _worldPrefab = null;
        _perkAllowedRole = CharacterRole.Both; _t1Desc = ""; _t2Desc = ""; _t3Desc = "";
        _skinCharacter = null; _isDefaultSkin = false; _skinPrefab = null; _skinMaterials = null;
    }
}
