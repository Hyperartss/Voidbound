using Unity.Netcode;
using UnityEngine;

public class LoadoutUI : MonoBehaviour
{
    private Texture2D _whiteTex, _panelBg, _slotBg, _slotGreen, _slotPurple, _slotGold,
                      _btnBg, _btnHov, _btnAct;
    private GUIStyle _headerStyle, _labelStyle, _slotStyle, _sectionStyle, _perkSlotStyle,
                     _priceStyle, _bottomBtnStyle, _iconBtnStyle, _selectedIconStyle;
    private int _selectedIcon = 0;
    private int _gridPage = 0;
    private int _gridCols = 5, _gridRows = 3;
    private bool _wasActive;
    private string[] _iconLabels = { "\u25A0", "\u2666", "\u2605", "\u25C8", "$" };
    private string[] _iconTooltips = { "INVENTORY", "LOADOUT", "CHARACTERS", "PROFILE", "STORE" };

    void Awake()
    {
        _whiteTex = new Texture2D(1, 1);
        _whiteTex.SetPixel(0, 0, Color.white);
        _whiteTex.Apply();

        var dark = new Color(0, 0, 0, 0.35f);
        var btn = new Color(0.12f, 0.12f, 0.12f, 0.5f);
        var hov = new Color(0.22f, 0.22f, 0.22f, 0.6f);
        var act = new Color(0.30f, 0.30f, 0.30f, 0.7f);
        _panelBg = MakeTex(dark);
        _btnBg = MakeTex(btn); _btnHov = MakeTex(hov); _btnAct = MakeTex(act);
        _slotBg = MakeTex(new Color(0.12f, 0.08f, 0.15f, 0.7f));
        _slotGreen = MakeTex(new Color(0.10f, 0.25f, 0.10f, 0.7f));
        _slotPurple = MakeTex(new Color(0.25f, 0.10f, 0.30f, 0.7f));
        _slotGold = MakeTex(new Color(0.30f, 0.25f, 0.05f, 0.7f));

        _headerStyle = new GUIStyle
        {
            normal = { textColor = new Color(0.95f, 0.95f, 0.95f) },
            fontSize = 16, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleLeft,
            padding = new RectOffset(8, 4, 8, 8)
        };
        _sectionStyle = new GUIStyle
        {
            normal = { textColor = new Color(0.80f, 0.80f, 0.80f) },
            fontSize = 13, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleLeft,
            padding = new RectOffset(8, 4, 6, 4)
        };
        _labelStyle = new GUIStyle
        {
            normal = { textColor = new Color(0.74f, 0.74f, 0.74f) },
            fontSize = 12, alignment = TextAnchor.MiddleLeft,
            padding = new RectOffset(8, 4, 4, 4)
        };
        _slotStyle = new GUIStyle
        {
            normal = { background = _slotBg, textColor = new Color(0.88f, 0.88f, 0.88f) },
            fontSize = 10, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleCenter
        };
        _perkSlotStyle = new GUIStyle
        {
            normal = { background = _slotPurple, textColor = new Color(0.92f, 0.92f, 0.92f) },
            fontSize = 9, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleCenter
        };
        _priceStyle = new GUIStyle
        {
            normal = { textColor = new Color(0.92f, 0.88f, 0.55f) },
            fontSize = 13, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleRight
        };
        _bottomBtnStyle = new GUIStyle
        {
            normal = { background = _btnBg, textColor = new Color(0.80f, 0.80f, 0.80f) },
            hover = { background = _btnHov, textColor = new Color(0.97f, 0.97f, 0.97f) },
            active = { background = _btnAct, textColor = new Color(1, 1, 1) },
            fontSize = 13, alignment = TextAnchor.MiddleCenter, fontStyle = FontStyle.Bold,
            padding = new RectOffset(14, 14, 8, 8), fixedHeight = 34
        };
        _iconBtnStyle = new GUIStyle
        {
            normal = { background = _btnBg, textColor = new Color(0.72f, 0.72f, 0.72f) },
            hover = { background = _btnHov, textColor = new Color(0.92f, 0.92f, 0.92f) },
            active = { background = _btnAct, textColor = new Color(1, 1, 1) },
            fontSize = 15, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleCenter,
            margin = new RectOffset(2, 2, 2, 2)
        };
        _selectedIconStyle = new GUIStyle
        {
            normal = { background = _btnAct, textColor = new Color(1, 1, 1) },
            hover = { background = _btnAct, textColor = new Color(1, 1, 1) },
            active = { background = _btnAct, textColor = new Color(1, 1, 1) },
            fontSize = 15, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleCenter,
            margin = new RectOffset(2, 2, 2, 2)
        };
    }

    Texture2D MakeTex(Color c) { var t = new Texture2D(1, 1); t.SetPixel(0, 0, c); t.Apply(); return t; }
    void OnDestroy() { foreach (var t in new[] { _whiteTex, _panelBg, _slotBg, _slotGreen, _slotPurple, _slotGold, _btnBg, _btnHov, _btnAct }) if (t != null) Destroy(t); }

    void OnGUI()
    {
        if (UIActive.current != UIActive.Screen.Loadout) return;
        if (!_wasActive)
        {
            _wasActive = true;
            var cam = FindFirstObjectByType<LobbyCameraController>();
            if (cam != null) cam.MoveToInventory();
        }
        float s = Screen.height / 1080f;

        DrawIconRail(s);
        DrawMainPanel(s);
        DrawCurrency(s);
        DrawBottomBar(s);
    }

    // ── Left Rail ──

    void DrawIconRail(float s)
    {
        float size = 40 * s, gap = 6 * s, x = 6 * s;
        float totalH = _iconLabels.Length * (size + gap);
        float startY = Screen.height / 2f - totalH / 2f;

        GUILayout.BeginArea(new Rect(x, startY, size + 8 * s, totalH));
        for (int i = 0; i < _iconLabels.Length; i++)
        {
            var style = i == _selectedIcon ? _selectedIconStyle : _iconBtnStyle;
            Color tc = GUI.contentColor;
            if (GUILayout.Button(_iconLabels[i], style, GUILayout.Width(size), GUILayout.Height(size)))
                _selectedIcon = i;
            GUILayout.Space(gap);
        }
        GUILayout.EndArea();
    }

    // ── Main Panel ──

    void DrawMainPanel(float s)
    {
        float px = 60 * s, py = 16 * s, pw = Screen.width - 80 * s, ph = Screen.height - 80 * s;
        GUILayout.BeginArea(new Rect(px, py, pw, ph));

        GUILayout.Label(_iconTooltips[_selectedIcon], _headerStyle);
        GUILayout.Space(4 * s);

        switch (_selectedIcon)
        {
            case 0: DrawInventoryGrid(s); break;
            case 1: DrawLoadoutView(s); break;
            case 2: DrawCharacterSelect(s); break;
            case 3: DrawProfileView(s); break;
            case 4: DrawStoreButton(s); break;
        }

        GUILayout.EndArea();
    }

    // ── Inventory Grid (Icon 0) ──

    void DrawInventoryGrid(float s)
    {
        var loadout = GetLoadout();
        var loadoutName = !string.IsNullOrEmpty(loadout.itemName) ? loadout.itemName : null;

        GUILayout.Label("EQUIPPED ITEM", _sectionStyle);
        GUILayout.BeginHorizontal();
        GUILayout.Space(8 * s);
        if (loadoutName != null)
            DrawSlotBox(48 * s, 48 * s, loadoutName, _slotGreen, s);
        else
            DrawSlotBox(48 * s, 48 * s, "EMPTY", _slotBg, s);
        GUILayout.EndHorizontal();

        GUILayout.Space(12 * s);
        GUILayout.Label("OWNED ITEMS (click to equip)", _sectionStyle);

        var inv = PlayerInventory.Instance;
        var items = inv.ownedItems;
        if (items.Count == 0)
        {
            GUILayout.Label("No items owned. Visit the shop!", _labelStyle);
            return;
        }

        int perPage = _gridCols * _gridRows;
        int totalPages = Mathf.Max(1, (items.Count + perPage - 1) / perPage);
        _gridPage = Mathf.Clamp(_gridPage, 0, totalPages - 1);
        int start = _gridPage * perPage;

        for (int row = 0; row < _gridRows; row++)
        {
            GUILayout.BeginHorizontal();
            GUILayout.Space(8 * s);
            for (int col = 0; col < _gridCols; col++)
            {
                int idx = start + row * _gridCols + col;
                if (idx < items.Count)
                {
                    string itemName = items[idx];
                    bool isEquipped = itemName == loadoutName;
                    var tex = isEquipped ? _slotGold : (idx % 2 == 0 ? _slotGreen : _slotPurple);
                    var style = new GUIStyle(_bottomBtnStyle)
                    {
                        normal = { background = tex, textColor = new Color(0.9f, 0.9f, 0.9f) },
                        fontSize = 10,
                        padding = new RectOffset(4, 4, 4, 4)
                    };
                    if (GUILayout.Button(itemName, style, GUILayout.Width(60 * s), GUILayout.Height(52 * s)))
                    {
                        var role = UIActive.loadoutIsKiller ? CharacterRole.Killer : CharacterRole.Survivor;
                        PlayerLoadout.Instance.EquipItem(role, itemName);
                    }
                    GUILayout.Space(4 * s);
                }
                else
                {
                    DrawSlotBox(52 * s, 52 * s, "", _slotBg, s);
                    GUILayout.Space(4 * s);
                }
            }
            GUILayout.EndHorizontal();
            GUILayout.Space(4 * s);
        }

        // Pagination
        GUILayout.Space(6 * s);
        GUILayout.BeginHorizontal();
        GUILayout.FlexibleSpace();
        if (_gridPage > 0 && GUILayout.Button("\u25C0", _bottomBtnStyle, GUILayout.Width(32 * s)))
            _gridPage--;
        GUILayout.Space(8 * s);
        GUILayout.Label("PAGE " + (_gridPage + 1) + "/" + totalPages, _labelStyle);
        GUILayout.Space(8 * s);
        if (_gridPage < totalPages - 1 && GUILayout.Button("\u25B6", _bottomBtnStyle, GUILayout.Width(32 * s)))
            _gridPage++;
        GUILayout.FlexibleSpace();
        GUILayout.EndHorizontal();
    }

    // ── Loadout View (Icon 1) ──

    void DrawLoadoutView(float s)
    {
        var loadout = GetLoadout();

        GUILayout.Label("ADD-ONS", _sectionStyle);
        GUILayout.BeginHorizontal();
        GUILayout.Space(8 * s);
        DrawSlotBox(44 * s, 44 * s, string.IsNullOrEmpty(loadout.itemName) ? "ITEM" : loadout.itemName, _slotGreen, s);
        GUILayout.Space(6 * s);
        DrawSlotBox(36 * s, 36 * s, "+1", _slotPurple, s);
        GUILayout.Space(6 * s);
        DrawSlotBox(36 * s, 36 * s, "+2", _slotBg, s);
        GUILayout.EndHorizontal();

        GUILayout.Space(12 * s);
        GUILayout.Label("OFFERING", _sectionStyle);
        GUILayout.BeginHorizontal();
        GUILayout.Space(8 * s);
        DrawSlotBox(40 * s, 40 * s, "\u2B21", _slotBg, s);
        GUILayout.EndHorizontal();

        GUILayout.Space(12 * s);
        GUILayout.Label("PERKS", _sectionStyle);
        GUILayout.BeginHorizontal();
        GUILayout.Space(8 * s);
        for (int i = 0; i < 4; i++)
        {
            string perk = i < loadout.perkNames.Length ? loadout.perkNames[i] : "";
            string label = string.IsNullOrEmpty(perk) ? "\u25C7" : perk;
            DrawSlotBox(42 * s, 42 * s, label, string.IsNullOrEmpty(perk) ? _slotBg : _slotPurple, s);
            GUILayout.Space(6 * s);
        }
        GUILayout.EndHorizontal();

        // Perk equipping
        GUILayout.Space(16 * s);
        GUILayout.Label("AVAILABLE PERKS (click to equip)", _sectionStyle);
        var perks = LobbyManager.Instance?.availablePerks;
        if (perks != null)
        {
            var role = UIActive.loadoutIsKiller ? CharacterRole.Killer : CharacterRole.Survivor;
            foreach (var perk in perks)
            {
                if (!perk.CanEquip(role)) continue;
                if (GUILayout.Button(perk.perkName, _bottomBtnStyle))
                {
                    // Find first empty slot or replace first
                    var lo = GetLoadout();
                    int slot = -1;
                    for (int i = 0; i < lo.perkNames.Length; i++)
                        if (string.IsNullOrEmpty(lo.perkNames[i])) { slot = i; break; }
                    if (slot < 0) slot = 0;
                    PlayerLoadout.Instance.EquipPerk(role, slot, perk.perkName);
                }
            }
        }
    }

    // ── Character Select (Icon 2) ──

    void DrawCharacterSelect(float s)
    {
        var mgr = LobbyManager.Instance;
        var inv = PlayerInventory.Instance;
        bool isKiller = UIActive.loadoutIsKiller;
        System.Collections.IList catalog = null;
        if (mgr != null)
            catalog = isKiller ? (System.Collections.IList)mgr.availableKillers : (System.Collections.IList)mgr.availableSurvivors;
        var owned = isKiller ? inv.ownedKillers : inv.ownedSurvivors;

        GUILayout.Label(isKiller ? "KILLERS" : "SURVIVORS", _sectionStyle);

        if (catalog == null || catalog.Count == 0)
        {
            GUILayout.Label("No characters found. Create some with Voidbound \u2192 Asset Creator.", _labelStyle);
            return;
        }

        var loadout = GetLoadout();
        foreach (CharacterData ch in catalog)
        {
            bool unlocked = owned.Contains(ch.characterName) || ch.isFree;
            string label = ch.characterName + (unlocked ? "" : " [LOCKED]");
            bool isCurrent = loadout.characterName == ch.characterName;

            GUILayout.BeginHorizontal();
            if (GUILayout.Button(label, isCurrent ? new GUIStyle(_bottomBtnStyle)
            { normal = { background = _slotGold, textColor = new Color(1, 1, 1) }, fontStyle = FontStyle.Bold } : _bottomBtnStyle))
            {
                if (unlocked)
                {
                    var role = isKiller ? CharacterRole.Killer : CharacterRole.Survivor;
                    PlayerLoadout.Instance.EquipCharacter(role, ch.characterName);
                }
            }
            if (unlocked && !isCurrent && GUILayout.Button("SELECT", _bottomBtnStyle, GUILayout.Width(70 * s)))
            {
                var role = isKiller ? CharacterRole.Killer : CharacterRole.Survivor;
                PlayerLoadout.Instance.EquipCharacter(role, ch.characterName);
            }
            GUILayout.EndHorizontal();
            GUILayout.Space(2 * s);
        }
    }

    // ── Profile (Icon 3) ──

    void DrawProfileView(float s)
    {
        var inv = PlayerInventory.Instance;
        GUILayout.Label("PLAYER STATS", _sectionStyle);
        GUILayout.Label("Bloodpoints: " + inv.bloodpoints, _labelStyle);
        GUILayout.Label("Shards: " + inv.shards, _labelStyle);
        GUILayout.Label("Killers owned: " + inv.ownedKillers.Count, _labelStyle);
        GUILayout.Label("Survivors owned: " + inv.ownedSurvivors.Count, _labelStyle);
        GUILayout.Label("Items owned: " + inv.ownedItems.Count, _labelStyle);
        GUILayout.Label("Perks owned: " + inv.ownedPerks.Count, _labelStyle);
    }

    // ── Store (Icon 4) ──

    void DrawStoreButton(float s)
    {
        GUILayout.Space(20 * s);
        GUILayout.Label("Go to the Store to buy new items, characters, and perks.", _labelStyle);
        if (GUILayout.Button("OPEN STORE", _bottomBtnStyle, GUILayout.Width(160 * s), GUILayout.Height(40 * s)))
            UIActive.current = UIActive.Screen.Store;
    }

    // ── Currency (top-right) ──

    void DrawCurrency(float s)
    {
        var inv = PlayerInventory.Instance;
        GUILayout.BeginArea(new Rect(Screen.width - 210 * s, 8 * s, 200 * s, 50 * s));
        GUILayout.BeginHorizontal();
        GUILayout.Label("\u2665  " + inv.bloodpoints, _priceStyle);
        GUILayout.Space(10 * s);
        GUILayout.Label("\u25C6  " + inv.shards, _priceStyle);
        GUILayout.EndHorizontal();
        GUILayout.EndArea();
    }

    // ── Bottom Bar ──

    void DrawBottomBar(float s)
    {
        float by = Screen.height - 44 * s;

        GUILayout.BeginArea(new Rect(16 * s, by, 300 * s, 40 * s));
        GUILayout.BeginHorizontal();
        if (GUILayout.Button("\u25C0  BACK  [ESC]", _bottomBtnStyle))
        {
            _wasActive = false;
            var cam = FindFirstObjectByType<LobbyCameraController>();
            if (cam != null) cam.MoveToBase();
            UIActive.current = UIActive.Screen.MainMenu;
        }
        GUILayout.EndHorizontal();
        GUILayout.EndArea();

        float readyX = Screen.width - 200 * s;
        GUILayout.BeginArea(new Rect(readyX, by - 4 * s, 180 * s, 48 * s));
        bool isReady = LobbyManager.Instance != null && LobbyManager.Instance.IsReady(
            NetworkManager.Singleton != null ? NetworkManager.Singleton.LocalClientId : 0);
        var readyStyle = new GUIStyle(_bottomBtnStyle)
        {
            normal = { background = isReady ? _slotPurple : _slotGreen, textColor = new Color(0.95f, 0.95f, 0.95f) },
            fontSize = 14, fontStyle = FontStyle.Bold, fixedHeight = 44 * s
        };
        if (GUILayout.Button(isReady ? "READY \u2713" : "READY", readyStyle))
        {
            if (LobbyManager.Instance != null)
                LobbyManager.Instance.SendToggleReady();
        }
        GUILayout.EndArea();
    }

    // ── Helpers ──

    LoadoutSlot GetLoadout()
    {
        var role = UIActive.loadoutIsKiller ? CharacterRole.Killer : CharacterRole.Survivor;
        return PlayerLoadout.Instance.GetLoadout(role);
    }

    void DrawSlotBox(float w, float h, string label, Texture2D tex, float s)
    {
        var r = GUILayoutUtility.GetRect(w, h);
        GUI.DrawTexture(r, tex, ScaleMode.StretchToFill);
        GUI.Label(r, label, _slotStyle);
    }
}
