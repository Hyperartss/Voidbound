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

    private bool _showTutorial = true;

    [MenuItem("Voidbound/Asset Creator", priority = 100)]
    public static void OpenWindow()
    {
        var w = GetWindow<VoidboundAssetCreator>(true, "Voidbound Asset Creator");
        w.minSize = new Vector2(520, 620);
    }

    void OnGUI()
    {
        DrawTabs();
        EditorGUILayout.Space(6);
        DrawTutorialBox();
        EditorGUILayout.Space(6);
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

    void DrawTutorialBox()
    {
        _showTutorial = EditorGUILayout.Foldout(_showTutorial, "Tutorial / How To Use", true);
        if (!_showTutorial) return;

        EditorGUILayout.BeginVertical(EditorStyles.helpBox);
        EditorGUILayout.Space(2);

        switch (_selectedType)
        {
            case AssetType.Killer:
                EditorGUILayout.LabelField("Creating a Killer", EditorStyles.boldLabel);
                EditorGUILayout.HelpBox(
                    "Killers chase and sacrifice survivors. Each killer has unique stats that affect gameplay.\n\n" +
                    "• Name — What players see in menus. Make it memorable.\n" +
                    "• Prefab — Must have a NetworkObject component. This is what spawns in-game.\n" +
                    "• Portrait — Large image shown in character select (256x256+ recommended).\n" +
                    "• Icon — Small image for inventory/store displays.\n" +
                    "• Move Speed — Default 5.2. Higher = faster chase, lower = easier to loop.\n" +
                    "• Terror Radius — Default 32. The heartbeat detection range.\n" +
                    "• Attack Range/Angle — Determines lunge hitbox. Wider = easier hits.\n" +
                    "• Power — Give your killer a special ability! Name, description, and cooldown.",
                    MessageType.Info);
                break;

            case AssetType.Survivor:
                EditorGUILayout.LabelField("Creating a Survivor", EditorStyles.boldLabel);
                EditorGUILayout.HelpBox(
                    "Survivors repair generators, heal each other, and escape through exit gates.\n\n" +
                    "• Name — What players see in menus.\n" +
                    "• Prefab — Must have a NetworkObject. Spawned in-game.\n" +
                    "• Portrait — Large image for character select (256x256+ recommended).\n" +
                    "• Icon — Small image for inventory displays.\n" +
                    "• Walk/Sprint/Crouch Speed — Default 4/6/2. Affects movement feel.\n" +
                    "• Interaction Speeds — Multipliers for repair, heal, unhook (0.5x to 2x).\n" +
                    "  1.0 = normal speed, 0.5 = half speed (harder), 2.0 = double speed (easier).\n" +
                    "• Sounds — Hurt and sacrifice audio clips play on those events.",
                    MessageType.Info);
                break;

            case AssetType.Item:
                EditorGUILayout.LabelField("Creating an Item", EditorStyles.boldLabel);
                EditorGUILayout.HelpBox(
                    "Items are carried into a match and provide tools for survival or sabotage.\n\n" +
                    "• Name — Displayed in store and loadout.\n" +
                    "• Category — Determines behavior: Medkit (heal), Toolbox (repair), Flashlight (blind), Map, Key, Flashbang.\n" +
                    "• Icon — Shown in store, inventory, and loadout cards.\n" +
                    "• World Prefab — In-world pickup object (must have NetworkObject).\n" +
                    "• Rarity Tier — 0=Common, 1=Uncommon, 2=Rare, 3=Very Rare.\n" +
                    "• Max Charges — How many times the item can be used before breaking.\n" +
                    "• Pricing — BP (earned) and Shards (premium) cost in the store.",
                    MessageType.Info);
                break;

            case AssetType.Perk:
                EditorGUILayout.LabelField("Creating a Perk", EditorStyles.boldLabel);
                EditorGUILayout.HelpBox(
                    "Perks are passive abilities that modify gameplay. Each loadout has 4 perk slots.\n\n" +
                    "• Name — Displayed on perk cards in the loadout grid.\n" +
                    "• Allowed Role — Can be Killer-only, Survivor-only, or Both.\n" +
                    "• Icon — Shown in the 2x2 perk grid in loadout (64x64 recommended).\n" +
                    "• Tier Descriptions — Perks have 3 tiers that grow stronger.\n" +
                    "  Tier 1: weakest effect (unlocked at character level 1)\n" +
                    "  Tier 2: medium effect (unlocked at level 2)\n" +
                    "  Tier 3: strongest effect (unlocked at level 3)\n\n" +
                    "TIP: Describe the MECHANICAL effect, not flavor. 'Increases repair speed by 10%' not 'You fix things faster.'",
                    MessageType.Info);
                break;

            case AssetType.Skin:
                EditorGUILayout.LabelField("Creating a Skin", EditorStyles.boldLabel);
                EditorGUILayout.HelpBox(
                    "Skins change the visual appearance of a character.\n\n" +
                    "• Name — Displayed in store and loadout.\n" +
                    "• Character — Which character this skin applies to (drag the CharacterData asset here).\n" +
                    "• Icon/Portrait — Images shown in UI.\n" +
                    "• Is Default — Check if this is the default appearance (can't be removed).\n" +
                    "• Skin Prefab — OPTIONAL. If set, replaces the entire character prefab.\n" +
                    "• Skin Materials — OPTIONAL. Override specific materials on the original mesh.\n" +
                    "  Leave both empty to keep the default appearance (useful for color variants via materials only).\n" +
                    "• Pricing — BP and Shard cost in the store.",
                    MessageType.Info);
                break;
        }

        EditorGUILayout.Space(2);
        EditorGUILayout.EndVertical();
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
            _isFree = EditorGUILayout.Toggle("Is Free (auto-owned)", _isFree);
        }
        if (_selectedType is AssetType.Killer or AssetType.Survivor)
        {
            EditorGUILayout.Space(2);
            EditorGUILayout.LabelField("Visual Assets", EditorStyles.boldLabel);
            _prefab = (GameObject)EditorGUILayout.ObjectField("Character Prefab", _prefab, typeof(GameObject), false);
            _portrait = (Sprite)EditorGUILayout.ObjectField("Portrait (large)", _portrait, typeof(Sprite), false);
        }
        EditorGUILayout.Space(2);
        _icon = (Sprite)EditorGUILayout.ObjectField("Icon (small)", _icon, typeof(Sprite), false);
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
        EditorGUILayout.HelpBox("Movement & chase stats that define how this killer plays.", MessageType.None);
        _moveSpeed = EditorGUILayout.FloatField("Move Speed", _moveSpeed);
        _carrySpeedMult = EditorGUILayout.FloatField("Carry Speed Multiplier", _carrySpeedMult);

        EditorGUILayout.Space(2);
        EditorGUILayout.HelpBox("Detection & attack — controls how the killer finds and hits survivors.", MessageType.None);
        _terrorRadius = EditorGUILayout.FloatField("Terror Radius", _terrorRadius);
        _attackRange = EditorGUILayout.FloatField("Attack Range", _attackRange);
        _attackAngle = EditorGUILayout.FloatField("Attack Angle", _attackAngle);
        _attackCooldown = EditorGUILayout.FloatField("Attack Cooldown", _attackCooldown);
        _hookRange = EditorGUILayout.FloatField("Hook Range", _hookRange);

        EditorGUILayout.Space(2);
        EditorGUILayout.HelpBox("Camera settings for first-person view during the match.", MessageType.None);
        _camPos = EditorGUILayout.Vector3Field("Camera Position", _camPos);
        _fov = EditorGUILayout.FloatField("Field of View", _fov);

        EditorGUILayout.Space(2);
        EditorGUILayout.HelpBox("Special power — defines the killer's unique ability.", MessageType.None);
        _powerName = EditorGUILayout.TextField("Power Name", _powerName);
        _powerDesc = EditorGUILayout.TextField("Power Description", _powerDesc);
        _powerCooldown = EditorGUILayout.FloatField("Power Cooldown", _powerCooldown);
    }

    void DrawSurvivorFields()
    {
        EditorGUILayout.HelpBox("Movement speeds for different states of the survivor.", MessageType.None);
        _walkSpeed = EditorGUILayout.FloatField("Walk Speed", _walkSpeed);
        _sprintSpeed = EditorGUILayout.FloatField("Sprint Speed", _sprintSpeed);
        _crouchSpeed = EditorGUILayout.FloatField("Crouch Speed", _crouchSpeed);
        _injuredMult = EditorGUILayout.FloatField("Injured Speed Multiplier", _injuredMult);

        EditorGUILayout.Space(2);
        EditorGUILayout.HelpBox("How fast this survivor performs key objectives. 1.0 = normal, 2.0 = twice as fast.", MessageType.None);
        _repairMult = EditorGUILayout.Slider("Repair Speed", _repairMult, 0.5f, 2f);
        _healMult = EditorGUILayout.Slider("Heal Speed", _healMult, 0.5f, 2f);
        _unhookMult = EditorGUILayout.Slider("Unhook Speed", _unhookMult, 0.5f, 2f);

        EditorGUILayout.Space(2);
        EditorGUILayout.HelpBox("Audio feedback for key events.", MessageType.None);
        _hurtSound = (AudioClip)EditorGUILayout.ObjectField("Hurt Sound", _hurtSound, typeof(AudioClip), false);
        _sacSound = (AudioClip)EditorGUILayout.ObjectField("Sacrifice Sound", _sacSound, typeof(AudioClip), false);
    }

    void DrawItemFields()
    {
        EditorGUILayout.HelpBox("Category determines how the item behaves in-game.", MessageType.None);
        _itemCategory = (ItemCategory)EditorGUILayout.EnumPopup("Category", _itemCategory);

        EditorGUILayout.Space(2);
        EditorGUILayout.HelpBox("Rarity & usage — higher rarity = better stats but rarer.", MessageType.None);
        _rarityTier = EditorGUILayout.IntField("Rarity Tier (0-3)", _rarityTier);
        _maxCharges = EditorGUILayout.IntField("Max Charges", _maxCharges);

        EditorGUILayout.Space(2);
        _worldPrefab = (GameObject)EditorGUILayout.ObjectField("World Prefab (pickup)", _worldPrefab, typeof(GameObject), false);
    }

    void DrawPerkFields()
    {
        EditorGUILayout.HelpBox("Who can use this perk?", MessageType.None);
        _perkAllowedRole = (CharacterRole)EditorGUILayout.EnumPopup("Allowed Role", _perkAllowedRole);

        EditorGUILayout.Space(2);
        EditorGUILayout.HelpBox("Describe each tier's effect. Be specific about numbers/mechanics.", MessageType.None);
        _t1Desc = EditorGUILayout.TextField("Tier 1 Description", _t1Desc);
        _t2Desc = EditorGUILayout.TextField("Tier 2 Description", _t2Desc);
        _t3Desc = EditorGUILayout.TextField("Tier 3 Description", _t3Desc);
    }

    void DrawSkinFields()
    {
        EditorGUILayout.HelpBox("Which character does this skin belong to?", MessageType.None);
        _skinCharacter = (CharacterData)EditorGUILayout.ObjectField("Character", _skinCharacter, typeof(CharacterData), false);
        _isDefaultSkin = EditorGUILayout.Toggle("Is Default Skin", _isDefaultSkin);

        EditorGUILayout.Space(2);
        EditorGUILayout.HelpBox("Visual replacement. Either set a Skin Prefab OR override materials (or both).", MessageType.None);
        _skinPrefab = (GameObject)EditorGUILayout.ObjectField("Skin Prefab", _skinPrefab, typeof(GameObject), false);

        EditorGUILayout.Space(2);
        EditorGUILayout.LabelField("Material Overrides", EditorStyles.boldLabel);
        EditorGUILayout.BeginHorizontal();
        int count = EditorGUILayout.IntField("Material Count", _skinMaterials?.Length ?? 0);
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
        if (GUILayout.Button($"Create {ObjectNames.NicifyVariableName(_selectedType.ToString())}", GUILayout.Height(40)))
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
