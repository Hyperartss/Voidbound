using System.Collections.Generic;
using UnityEngine;

public class StoreUI : MonoBehaviour
{
    private Texture2D _whiteTex, _tabBg, _tabActiveBg, _panelBg, _btnBg, _btnHov, _btnAct;
    private GUIStyle _tabStyle, _tabActiveStyle, _sectionStyle, _itemStyle, _priceStyle,
                     _ownedStyle, _headerStyle, _carouselStyle, _bottomBtnStyle, _subItemStyle;
    private string _activeTab = "FEATURED";
    private string[] _tabs = { "FEATURED", "COLLECTIONS", "BUNDLES", "KILLERS", "SURVIVORS" };
    private Vector2 _scrollPos;
    private bool _wasActive;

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
        _tabBg = MakeTex(new Color(0.08f, 0.08f, 0.08f, 0.5f));
        _tabActiveBg = MakeTex(new Color(0.20f, 0.20f, 0.20f, 0.7f));

        _tabStyle = new GUIStyle
        {
            normal = { background = _tabBg, textColor = new Color(0.65f, 0.65f, 0.65f) },
            hover = { background = _tabActiveBg, textColor = new Color(0.92f, 0.92f, 0.92f) },
            active = { background = _tabActiveBg, textColor = new Color(1, 1, 1) },
            fontSize = 13, alignment = TextAnchor.MiddleCenter, fontStyle = FontStyle.Bold,
            padding = new RectOffset(18, 18, 8, 8), fixedHeight = 34
        };
        _tabActiveStyle = new GUIStyle(_tabStyle)
        {
            normal = { background = _tabActiveBg, textColor = new Color(1, 1, 1) },
        };
        _headerStyle = new GUIStyle
        {
            normal = { textColor = new Color(0.95f, 0.95f, 0.95f) },
            fontSize = 15, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleLeft,
            padding = new RectOffset(4, 4, 8, 4)
        };
        _sectionStyle = new GUIStyle
        {
            normal = { textColor = new Color(0.78f, 0.78f, 0.78f) },
            fontSize = 12, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleLeft,
            padding = new RectOffset(8, 4, 4, 4)
        };
        _itemStyle = new GUIStyle
        {
            normal = { background = _btnBg, textColor = new Color(0.88f, 0.88f, 0.88f) },
            hover = { background = _btnHov, textColor = new Color(0.97f, 0.97f, 0.97f) },
            active = { background = _btnAct, textColor = new Color(1, 1, 1) },
            fontSize = 14, alignment = TextAnchor.MiddleLeft, fontStyle = FontStyle.Bold,
            padding = new RectOffset(14, 8, 10, 10), stretchWidth = true, fixedHeight = 40
        };
        _subItemStyle = new GUIStyle
        {
            normal = { textColor = new Color(0.74f, 0.74f, 0.74f) },
            fontSize = 12, alignment = TextAnchor.MiddleLeft,
            padding = new RectOffset(18, 4, 4, 4)
        };
        _priceStyle = new GUIStyle
        {
            normal = { textColor = new Color(0.92f, 0.88f, 0.55f) },
            fontSize = 13, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleRight
        };
        _ownedStyle = new GUIStyle
        {
            normal = { textColor = new Color(0.45f, 0.75f, 0.45f) },
            fontSize = 12, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleRight
        };
        _bottomBtnStyle = new GUIStyle
        {
            normal = { background = _btnBg, textColor = new Color(0.80f, 0.80f, 0.80f) },
            hover = { background = _btnHov, textColor = new Color(0.97f, 0.97f, 0.97f) },
            active = { background = _btnAct, textColor = new Color(1, 1, 1) },
            fontSize = 13, alignment = TextAnchor.MiddleCenter, fontStyle = FontStyle.Bold,
            padding = new RectOffset(16, 16, 8, 8), fixedHeight = 34
        };
        _carouselStyle = new GUIStyle
        {
            normal = { background = MakeTex(new Color(0.08f, 0.08f, 0.10f, 0.5f)), textColor = new Color(0.92f, 0.92f, 0.92f) },
            fontSize = 15, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleCenter
        };
    }

    Texture2D MakeTex(Color c) { var t = new Texture2D(1, 1); t.SetPixel(0, 0, c); t.Apply(); return t; }
    void OnDestroy() { foreach (var t in new[] { _whiteTex, _tabBg, _tabActiveBg, _panelBg, _btnBg, _btnHov, _btnAct }) if (t != null) Destroy(t); }

    void OnGUI()
    {
        if (UIActive.current != UIActive.Screen.Store) return;
        if (!_wasActive)
        {
            _wasActive = true;
            var cam = FindFirstObjectByType<LobbyCameraController>();
            if (cam != null) cam.MoveToShop();
        }
        float s = Screen.height / 1080f;

        DrawTopBar(s);
        DrawContent(s, 50 * s, Screen.height - 100 * s);
        DrawBottomBar(s);
    }

    Vector2 _contentScroll;

    void DrawContent(float s, float y, float h)
    {
        Rect area = new Rect(20 * s, y, Screen.width - 40 * s, h - 10 * s);
        GUILayout.BeginArea(area);
        _contentScroll = GUILayout.BeginScrollView(_contentScroll, false, true);

        switch (_activeTab)
        {
            case "FEATURED": DrawFeaturedTab(s); break;
            case "KILLERS": DrawRoleTab(s, LobbyManager.Instance?.availableKillers, owned => owned.ownedKillers, "Killer"); break;
            case "SURVIVORS": DrawRoleTab(s, LobbyManager.Instance?.availableSurvivors, owned => owned.ownedSurvivors, "Survivor"); break;
            case "COLLECTIONS": DrawCollectionsTab(s); break;
            case "BUNDLES": DrawBundlesTab(s); break;
        }

        GUILayout.EndScrollView();
        GUILayout.EndArea();
    }

    void DrawTopBar(float s)
    {
        // Tabs
        float tabW = 120 * s, totalW = _tabs.Length * tabW + (_tabs.Length - 1) * 4;
        float startX = Screen.width / 2f - totalW / 2f;
        Rect bg = new Rect(startX - 12 * s, 6 * s, totalW + 24 * s, 36 * s);
        GUI.DrawTexture(bg, _tabBg, ScaleMode.StretchToFill);

        GUILayout.BeginArea(new Rect(startX, 8 * s, totalW, 32 * s));
        GUILayout.BeginHorizontal();
        for (int i = 0; i < _tabs.Length; i++)
        {
            bool active = _tabs[i] == _activeTab;
            if (GUILayout.Button(_tabs[i], active ? _tabActiveStyle : _tabStyle, GUILayout.Width(tabW)))
                _activeTab = _tabs[i];
            GUILayout.Space(4 * s);
        }
        GUILayout.EndHorizontal();
        GUILayout.EndArea();

        // Currency
        var inv = PlayerInventory.Instance;
        float cx = Screen.width - 200 * s;
        GUILayout.BeginArea(new Rect(cx, 6 * s, 190 * s, 36 * s));
        GUILayout.BeginHorizontal();
        GUILayout.Label("\u2665  " + inv.bloodpoints, _priceStyle);
        GUILayout.Space(10 * s);
        GUILayout.Label("\u25C6  " + inv.shards, _priceStyle);
        GUILayout.EndHorizontal();
        GUILayout.EndArea();
    }

    void DrawBottomBar(float s)
    {
        float by = Screen.height - 44 * s;
        GUILayout.BeginArea(new Rect(16 * s, by, 500 * s, 40 * s));
        GUILayout.BeginHorizontal();
        if (GUILayout.Button("\u25C0  MAIN MENU", _bottomBtnStyle))
        {
            _wasActive = false;
            var cam = FindFirstObjectByType<LobbyCameraController>();
            if (cam != null) cam.MoveToBase();
            UIActive.current = UIActive.Screen.MainMenu;
        }
        GUILayout.Space(6 * s);
        if (GUILayout.Button("REDEEM", _bottomBtnStyle)) { }
        GUILayout.Space(6 * s);
        if (GUILayout.Button("GET AURIC CELLS", _bottomBtnStyle)) { }
        GUILayout.EndHorizontal();
        GUILayout.EndArea();
    }

    // ── Tabs ──

    void DrawFeaturedTab(float s)
    {
        GUILayout.Label("FEATURED ITEMS", _headerStyle);
        GUILayout.Space(6 * s);

        var items = LobbyManager.Instance?.availableItems;
        if (items == null || items.Count == 0)
        {
            GUILayout.Label("No items in catalog. Create some with Voidbound \u2192 Asset Creator.", _sectionStyle);
            return;
        }

        var inv = PlayerInventory.Instance;
        foreach (var item in items)
        {
            bool owned = inv.ownedItems.Contains(item.itemName);
            GUILayout.BeginHorizontal();
            Rect iconR = GUILayoutUtility.GetRect(28 * s, 28 * s);
            GUI.DrawTexture(iconR, _whiteTex, ScaleMode.StretchToFill);
            GUILayout.Space(6 * s);
            GUILayout.Label(item.itemName, _itemStyle);
            GUILayout.FlexibleSpace();

            if (owned)
                GUILayout.Label("OWNED", _ownedStyle);
            else
            {
                string cost = item.bloodpointCost > 0 ? item.bloodpointCost + " BP" : "FREE";
                GUILayout.Label(cost, _priceStyle);
                GUILayout.Space(6 * s);
                if (GUILayout.Button("BUY", _bottomBtnStyle, GUILayout.Width(60 * s)))
                    TryBuy(item.itemName, "Item", item.bloodpointCost, item.shardCost);
            }
            GUILayout.EndHorizontal();
            GUILayout.Space(2 * s);
        }
    }

    void DrawRoleTab<T>(float s, List<T> catalog, System.Func<PlayerInventory, List<string>> ownedList, string typeName) where T : CharacterData
    {
        if (catalog == null || catalog.Count == 0)
        {
            GUILayout.Label("No " + typeName + " data found. Create some with Voidbound \u2192 Asset Creator.", _sectionStyle);
            return;
        }

        var inv = PlayerInventory.Instance;
        var owned = ownedList(inv);

        foreach (var ch in catalog)
        {
            bool has = owned.Contains(ch.characterName) || ch.isFree;
            GUILayout.BeginHorizontal();
            Rect iconR = GUILayoutUtility.GetRect(32 * s, 32 * s);
            GUI.DrawTexture(iconR, _whiteTex, ScaleMode.StretchToFill);
            GUILayout.Space(8 * s);
            GUILayout.Label(ch.characterName, _itemStyle);
            GUILayout.FlexibleSpace();

            if (has)
                GUILayout.Label("OWNED", _ownedStyle);
            else
            {
                string cost = ch.bloodpointCost > 0 ? ch.bloodpointCost + " BP" : "FREE";
                GUILayout.Label(cost, _priceStyle);
                GUILayout.Space(6 * s);
                if (GUILayout.Button("BUY", _bottomBtnStyle, GUILayout.Width(60 * s)))
                    TryBuy(ch.characterName, typeName, ch.bloodpointCost, ch.shardCost);
            }
            GUILayout.EndHorizontal();
            GUILayout.Space(2 * s);
        }
    }

    void DrawCollectionsTab(float s)
    {
        GUILayout.Label("COLLECTIONS", _headerStyle);
        GUILayout.Space(6 * s);
        GUILayout.Label("Coming soon.", _sectionStyle);
    }

    void DrawBundlesTab(float s)
    {
        GUILayout.Label("BUNDLES", _headerStyle);
        GUILayout.Space(6 * s);
        GUILayout.Label("Coming soon.", _sectionStyle);
    }

    void TryBuy(string name, string list, int bp, int sh)
    {
        var inv = PlayerInventory.Instance;
        if (bp == 0 && sh == 0) { inv.UnlockItem(name, list); return; }
        if (inv.CanAfford(bp, sh))
        {
            inv.Spend(bp, sh);
            inv.UnlockItem(name, list);
        }
    }
}
