using System.Collections;
using System.Collections.Generic;
using UnityEngine;

public class StoreUI : MonoBehaviour
{
    private Texture2D _bg, _barTop, _barBot, _btnN, _btnH, _btnA, _tabBg, _tabBgA, _glow,
                      _cardBg, _cardOwned, _goldLine;
    private GUIStyle _tab, _tabA, _section, _card, _cardO, _header, _bottom, _currency, _priceLabel, _cardText, _cardOText;
    private string _activeTab = "FEATURED";
    private string[] _tabs = { "FEATURED", "COLLECTIONS", "BUNDLES", "KILLERS", "SURVIVORS" };
    private Vector2 _scroll;
    private bool _wasActive;
    private float _lastS;

    void Awake()
    {
        _bg = UIHelper.Wood(32, 32, new Color(0.08f, 0.04f, 0.02f, 0.50f), new Color(0.14f, 0.08f, 0.04f, 0.50f));
        _barTop = UIHelper.Gradient(16, 16, new Color(0.15f, 0.10f, 0.05f, 0.80f), new Color(0.10f, 0.06f, 0.03f, 0.80f));
        _barBot = UIHelper.Gradient(16, 16, new Color(0.10f, 0.06f, 0.03f, 0.80f), new Color(0.08f, 0.04f, 0.02f, 0.85f));
        _glow = UIHelper.Gradient(16, 16, new Color(0.85f, 0.70f, 0.40f, 0.08f), new Color(0.85f, 0.70f, 0.40f, 0));
        _goldLine = UIHelper.Flat(new Color(0.75f, 0.62f, 0.25f, 0.40f), 8, 1);
        _cardBg = UIHelper.CardBack(24, 32);
        _cardOwned = UIHelper.Bordered(16, 20, new Color(0.04f, 0.18f, 0.04f, 0.70f), new Color(0.08f, 0.30f, 0.08f, 0.80f), 1);

        var btn = new Color(0.12f, 0.08f, 0.04f, 0.50f);
        var btnH = new Color(0.20f, 0.14f, 0.08f, 0.60f);
        var btnA = new Color(0.28f, 0.20f, 0.12f, 0.70f);
        _btnN = UIHelper.Bordered(8, 8, btn, new Color(0.18f, 0.12f, 0.06f, 0.60f), 1);
        _btnH = UIHelper.Bordered(8, 8, btnH, new Color(0.25f, 0.18f, 0.10f, 0.65f), 1);
        _btnA = UIHelper.Bordered(8, 8, btnA, new Color(0.22f, 0.15f, 0.08f, 0.70f), 1);
        _tabBg = UIHelper.Bordered(8, 8, new Color(0.06f, 0.04f, 0.02f, 0.55f), new Color(0.12f, 0.08f, 0.04f, 0.60f), 1);
        _tabBgA = UIHelper.Bordered(8, 8, new Color(0.18f, 0.12f, 0.06f, 0.70f), new Color(0.75f, 0.62f, 0.25f, 0.50f), 1);

        _tab = new GUIStyle { normal = { background = _tabBg, textColor = new Color(0.70f, 0.65f, 0.55f) }, hover = { background = _tabBgA, textColor = new Color(0.90f, 0.85f, 0.70f) }, active = { background = _tabBgA, textColor = new Color(1, 1, 1) }, fontSize = 13, alignment = TextAnchor.MiddleCenter, fontStyle = FontStyle.Bold, padding = new RectOffset(18, 18, 8, 8), fixedHeight = 34 };
        _tabA = new GUIStyle(_tab) { normal = { background = _tabBgA, textColor = new Color(1, 0.95f, 0.80f) } };
        _header = new GUIStyle { normal = { textColor = new Color(1, 0.90f, 0.60f) }, fontSize = 18, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleCenter, padding = new RectOffset(4, 4, 8, 4) };
        _section = new GUIStyle { normal = { textColor = new Color(0.85f, 0.80f, 0.72f) }, fontSize = 14, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleLeft, padding = new RectOffset(8, 4, 10, 6) };
        _card = new GUIStyle { normal = { background = _cardBg, textColor = new Color(0.90f, 0.90f, 0.90f) }, hover = { background = _btnH, textColor = new Color(1, 1, 1) }, active = { background = _btnA, textColor = new Color(1, 1, 1) }, fontSize = 10, fontStyle = FontStyle.Bold, alignment = TextAnchor.LowerCenter, padding = new RectOffset(4, 4, 4, 4) };
        _cardO = new GUIStyle { normal = { background = _cardOwned, textColor = new Color(0.50f, 0.85f, 0.50f) }, fontSize = 10, fontStyle = FontStyle.Bold, alignment = TextAnchor.LowerCenter, padding = new RectOffset(4, 4, 4, 4) };
        _bottom = new GUIStyle { normal = { background = _btnN, textColor = new Color(0.82f, 0.78f, 0.70f) }, hover = { background = _btnH, textColor = new Color(0.95f, 0.92f, 0.85f) }, active = { background = _btnA, textColor = new Color(1, 1, 1) }, fontSize = 13, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleCenter, padding = new RectOffset(14, 14, 8, 8), fixedHeight = 36 };
        _currency = new GUIStyle { normal = { textColor = new Color(0.92f, 0.85f, 0.50f) }, fontSize = 14, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleRight, padding = new RectOffset(8, 8, 4, 4) };
        _priceLabel = new GUIStyle { normal = { textColor = new Color(0.92f, 0.85f, 0.50f) }, fontSize = 11, fontStyle = FontStyle.Bold, alignment = TextAnchor.LowerCenter };
        _cardText = new GUIStyle { normal = { textColor = new Color(0.90f, 0.90f, 0.90f) }, fontSize = 10, fontStyle = FontStyle.Bold, alignment = TextAnchor.LowerCenter, padding = new RectOffset(4, 4, 4, 4) };
        _cardOText = new GUIStyle { normal = { textColor = new Color(0.50f, 0.85f, 0.50f) }, fontSize = 10, fontStyle = FontStyle.Bold, alignment = TextAnchor.LowerCenter, padding = new RectOffset(4, 4, 4, 4) };
        ApplyScale(Screen.height / 1080f);
    }

    void OnDestroy() { foreach (var t in new[] { _bg, _barTop, _barBot, _btnN, _btnH, _btnA, _tabBg, _tabBgA, _glow, _cardBg, _cardOwned, _goldLine }) if (t != null) Object.Destroy(t); }

    void OnGUI()
    {
        if (UIActive.current != UIActive.Screen.Store) return;
        if (!_wasActive) { _wasActive = true; var c = FindFirstObjectByType<LobbyCameraController>(); if (c != null) c.MoveToShop(); }
        float s = Screen.height / 1080f;
        if (Mathf.Abs(s - _lastS) > 0.001f) { _lastS = s; ApplyScale(s); }

        GUI.DrawTexture(new Rect(0, 0, Screen.width, Screen.height), _bg, ScaleMode.StretchToFill);
        DrawTop(s);
        DrawContent(s, 86 * s, Screen.height - 136 * s);
        DrawBot(s);
    }

    void DrawTop(float s)
    {
        float bh = 52 * s;
        GUI.DrawTexture(new Rect(0, 0, Screen.width, bh), _barTop, ScaleMode.StretchToFill);
        UIHelper.DrawBorder(new Rect(0, 0, Screen.width, bh), new Color(0.75f, 0.62f, 0.25f, 0.30f), 1);

        GUILayout.BeginArea(new Rect(10 * s, 4 * s, Screen.width - 20 * s, bh - 4 * s));
        GUILayout.BeginHorizontal();
        GUILayout.Label("\u2615  T H E   B A R", _header);
        GUILayout.FlexibleSpace();
        if (PlayerInventory.Instance != null)
            GUILayout.Label($"\u25C6 {PlayerInventory.Instance.bloodpoints} BP  \u2605 {PlayerInventory.Instance.shards}", _currency);
        GUILayout.EndHorizontal();
        GUILayout.EndArea();

        float tabW = 120 * s, xOff = 10 * s;
        for (int i = 0; i < _tabs.Length; i++)
        {
            var st = _tabs[i] == _activeTab ? _tabA : _tab;
            if (GUI.Button(new Rect(xOff + i * (tabW + 4 * s), bh, tabW, 30 * s), _tabs[i], st))
                _activeTab = _tabs[i];
        }
    }

    void DrawContent(float s, float y, float h)
    {
        Rect area = new Rect(12 * s, y, Screen.width - 24 * s, h - 4 * s);
        GUILayout.BeginArea(area);
        _scroll = GUILayout.BeginScrollView(_scroll, false, true);
        switch (_activeTab)
        {
            case "FEATURED": DrawFeatured(s); break;
            case "KILLERS": DrawCharGrid(s, LobbyManager.Instance?.availableKillers, "KILLERS"); break;
            case "SURVIVORS": DrawCharGrid(s, LobbyManager.Instance?.availableSurvivors, "SURVIVORS"); break;
            case "COLLECTIONS": GUILayout.Label("Collections \u2014 coming soon", _section); break;
            case "BUNDLES": GUILayout.Label("Bundles \u2014 coming soon", _section); break;
        }
        GUILayout.EndScrollView();
        GUILayout.EndArea();
    }

    void DrawBot(float s)
    {
        float bh = 46 * s;
        GUI.DrawTexture(new Rect(0, Screen.height - bh, Screen.width, bh), _barBot, ScaleMode.StretchToFill);
        UIHelper.DrawBorder(new Rect(0, Screen.height - bh, Screen.width, bh), new Color(0.75f, 0.62f, 0.25f, 0.30f), 1);
        GUILayout.BeginArea(new Rect(16 * s, Screen.height - bh, Screen.width - 32 * s, bh));
        GUILayout.BeginHorizontal();
        if (GUILayout.Button("\u25C0  MAIN MENU", _bottom, GUILayout.Width(140 * s)))
        { _wasActive = false; var c = FindFirstObjectByType<LobbyCameraController>(); if (c != null) c.MoveToBase(); UIActive.current = UIActive.Screen.MainMenu; }
        GUILayout.FlexibleSpace();
        GUILayout.EndHorizontal();
        GUILayout.EndArea();
    }

    void DrawFeatured(float s)
    {
        var inv = PlayerInventory.Instance;
        GUILayout.Label("DAILY ROTATION", _section);
        DrawItemGrid(s, LobbyManager.Instance?.availableItems, "Item");
        GUILayout.Space(14 * s);
        GUILayout.Label("FEATURED PERKS", _section);
        DrawItemGrid(s, LobbyManager.Instance?.availablePerks, "Perk");
        GUILayout.Space(14 * s);
        GUILayout.Label("CHARACTERS", _section);
        DrawCharGrid(s, LobbyManager.Instance?.availableKillers, "KILLERS");
        GUILayout.Space(8 * s);
        DrawCharGrid(s, LobbyManager.Instance?.availableSurvivors, "SURVIVORS");
    }

    void DrawCharGrid(float s, IList chars, string label)
    {
        if (chars == null || chars.Count == 0) return;
        var inv = PlayerInventory.Instance;
        float cw = 130 * s, ch = 170 * s, gap = 12 * s;
        int perRow = Mathf.Max(1, (int)((Screen.width - 80 * s) / (cw + gap)));

        GUILayout.Label(label, _section);
        Rect lr = GUILayoutUtility.GetLastRect();
        float baseY = lr.yMax + gap;
        for (int i = 0; i < chars.Count; i++)
        {
            var cd = chars[i] as CharacterData;
            if (cd == null) continue;
            int row = i / perRow, col = i % perRow;
            float rx = col * (cw + gap), ry = row * (ch + gap) + baseY;
            bool own = cd is KillerData k ? inv?.ownedKillers.Contains(k.characterName) ?? false
                     : cd is SurvivorData sv ? inv?.ownedSurvivors.Contains(sv.characterName) ?? false
                     : false;
            var bg = new Rect(rx, ry, cw, ch);

            GUI.DrawTexture(bg, own ? _cardOwned : _cardBg);
            if (cd.portrait != null)
                GUI.DrawTexture(new Rect(rx + 6 * s, ry + 6 * s, cw - 12 * s, ch - 50 * s), cd.portrait.texture, ScaleMode.ScaleToFit);

            GUI.Label(new Rect(rx, ry + ch - 25 * s, cw, 25 * s), own ? cd.characterName : $"{cd.characterName}\n{cd.bloodpointCost} BP", own ? _cardOText : _cardText);
            if (GUI.Button(bg, GUIContent.none, GUIStyle.none))
            {
                if (!own && inv != null && cd.bloodpointCost > 0)
                {
                    if (inv.CanAfford(cd.bloodpointCost, cd.shardCost))
                    {
                        inv.Spend(cd.bloodpointCost, cd.shardCost);
                        inv.UnlockItem(cd.characterName, cd is KillerData ? "Killer" : "Survivor");
                    }
                }
            }
        }
        float totalH = baseY + ((chars.Count - 1) / perRow + 1) * (ch + gap);
        GUILayout.Space(totalH);
    }

    void DrawItemGrid<T>(float s, List<T> items, string cat) where T : ScriptableObject
    {
        if (items == null || items.Count == 0) { GUILayout.Label("Nothing here yet.", _section); return; }
        var inv = PlayerInventory.Instance;
        float cw = 110 * s, ch = 140 * s, gap = 10 * s;
        int perRow = Mathf.Max(1, (int)((Screen.width - 80 * s) / (cw + gap)));

        Rect lr = GUILayoutUtility.GetLastRect();
        float baseY = lr.yMax + gap;
        for (int i = 0; i < items.Count; i++)
        {
            var item = items[i];
            int row = i / perRow, col = i % perRow;
            float rx = col * (cw + gap), ry = row * (ch + gap) + baseY;
            bool own = item is ItemData it ? inv?.ownedItems.Contains(it.itemName) ?? false
                     : item is PerkData pk ? inv?.ownedPerks.Contains(pk.perkName) ?? false
                     : false;
            var bg = new Rect(rx, ry, cw, ch);

            GUI.DrawTexture(bg, own ? _cardOwned : _cardBg);
            var spr = item is ItemData it2 ? it2.icon : null;
            if (spr != null)
                GUI.DrawTexture(new Rect(rx + 6 * s, ry + 6 * s, cw - 12 * s, ch - 45 * s), spr.texture, ScaleMode.ScaleToFit);

            int bp = item is ItemData it3 ? it3.bloodpointCost : 0;
            GUI.Label(new Rect(rx, ry + ch - 22 * s, cw, 22 * s), own ? $"{item.name}\nOWNED" : $"{item.name}\n{bp} BP", own ? _cardOText : _cardText);
            if (GUI.Button(bg, GUIContent.none, GUIStyle.none))
            {
                if (!own && inv != null)
                {
                    string n = item is ItemData it4 ? it4.itemName : item is PerkData pk2 ? pk2.perkName : item.name;
                    string c = item is ItemData ? "Item" : "Perk";
                    int bpc = item is ItemData it5 ? it5.bloodpointCost : 0;
                    int shc = item is ItemData it6 ? it6.shardCost : 0;
                    if (inv.CanAfford(bpc, shc)) { inv.Spend(bpc, shc); inv.UnlockItem(n, c); }
                }
            }
        }
        GUILayout.Space(baseY + ((items.Count - 1) / perRow + 1) * (ch + gap));
    }

    void ApplyScale(float s)
    {
        int si(int v) => Mathf.RoundToInt(v * s);
        _tab.fontSize = si(13); _tab.padding = new RectOffset(si(18), si(18), si(8), si(8)); _tab.fixedHeight = si(34);
        _tabA.fontSize = si(13); _tabA.padding = new RectOffset(si(18), si(18), si(8), si(8)); _tabA.fixedHeight = si(34);
        _header.fontSize = si(18); _header.padding = new RectOffset(si(4), si(4), si(8), si(4));
        _section.fontSize = si(14); _section.padding = new RectOffset(si(8), si(4), si(10), si(6));
        _card.fontSize = si(10); _card.padding = new RectOffset(si(4), si(4), si(4), si(4));
        _cardO.fontSize = si(10); _cardO.padding = new RectOffset(si(4), si(4), si(4), si(4));
        _bottom.fontSize = si(13); _bottom.padding = new RectOffset(si(14), si(14), si(8), si(8)); _bottom.fixedHeight = si(36);
        _currency.fontSize = si(14); _currency.padding = new RectOffset(si(8), si(8), si(4), si(4));
        _priceLabel.fontSize = si(11);
        _cardText.fontSize = si(10); _cardText.padding = new RectOffset(si(4), si(4), si(4), si(4));
        _cardOText.fontSize = si(10); _cardOText.padding = new RectOffset(si(4), si(4), si(4), si(4));
    }
}
