using System.Collections;
using System.Collections.Generic;
using UnityEngine;

public class LoadoutUI : MonoBehaviour
{
    private Texture2D _felt, _panelBg, _btnN, _btnH, _btnA, _iconN, _iconA,
                      _cardBg, _cardFg, _perkBg, _chipBg, _goldLine;
    private GUIStyle _header, _section, _label, _card, _cardSel, _perkCard, _btn, _icon, _iconSel, _player, _chipLabel, _cardText, _cardSelText;
    private int _sel = 0;
    private bool _wasActive;
    private float _lastS;
    private string[] _icons = { "\u25A0", "\u2666", "\u2605", "\u25C8", "$" };
    private Vector2 _scroll;

    void Awake()
    {
        var felt = new Color(0.04f, 0.10f, 0.04f, 0.45f);
        var panel = new Color(0, 0, 0, 0.30f);
        var btn = new Color(0.10f, 0.08f, 0.06f, 0.50f);
        var btnH = new Color(0.18f, 0.14f, 0.10f, 0.60f);
        var btnA = new Color(0.25f, 0.20f, 0.14f, 0.70f);
        var goldF = new Color(0.75f, 0.62f, 0.25f, 0.70f);
        var cardR = new Color(0.22f, 0.04f, 0.04f, 0.75f);
        var cardW = new Color(0.90f, 0.88f, 0.82f, 0.85f);
        var perk = new Color(0.18f, 0.06f, 0.22f, 0.70f);
        var chip = new Color(0.15f, 0.12f, 0.04f, 0.70f);

        _felt = UIHelper.Felt(16, 16, felt);
        _panelBg = UIHelper.Flat(panel, 8, 8);
        _btnN = UIHelper.Bordered(8, 8, btn, new Color(0.15f, 0.12f, 0.08f, 0.6f), 1);
        _btnH = UIHelper.Bordered(8, 8, btnH, new Color(0.22f, 0.18f, 0.12f, 0.65f), 1);
        _btnA = UIHelper.Bordered(8, 8, btnA, new Color(0.18f, 0.14f, 0.08f, 0.7f), 1);
        _iconN = UIHelper.Bordered(8, 8, btn, new Color(0.15f, 0.12f, 0.08f, 0.6f), 1);
        _iconA = UIHelper.Bordered(8, 8, goldF, new Color(0.85f, 0.72f, 0.30f, 0.85f), 1);
        _cardBg = UIHelper.CardBack(32, 40);
        _cardFg = UIHelper.Rounded(32, 40, cardW, 4);
        _perkBg = UIHelper.Bordered(12, 8, perk, new Color(0.25f, 0.10f, 0.30f, 0.80f), 1);
        _chipBg = UIHelper.Bordered(8, 8, chip, new Color(0.75f, 0.62f, 0.25f, 0.50f), 1);
        _goldLine = UIHelper.Flat(new Color(0.75f, 0.62f, 0.25f, 0.40f), 8, 1);

        _header = new GUIStyle { normal = { textColor = new Color(0.92f, 0.92f, 0.92f) }, fontSize = 16, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleLeft, padding = new RectOffset(8, 4, 10, 6) };
        _section = new GUIStyle { normal = { textColor = new Color(0.82f, 0.78f, 0.70f) }, fontSize = 13, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleLeft, padding = new RectOffset(8, 4, 8, 4) };
        _label = new GUIStyle { normal = { textColor = new Color(0.75f, 0.75f, 0.75f) }, fontSize = 12, alignment = TextAnchor.MiddleLeft, padding = new RectOffset(8, 4, 4, 4) };
        _player = new GUIStyle { normal = { textColor = new Color(0.85f, 0.85f, 0.85f) }, fontSize = 13, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleLeft, padding = new RectOffset(8, 4, 4, 4) };
        _card = new GUIStyle { normal = { background = _cardBg, textColor = new Color(0.92f, 0.92f, 0.92f) }, fontSize = 11, fontStyle = FontStyle.Bold, alignment = TextAnchor.LowerCenter, padding = new RectOffset(6, 6, 8, 8) };
        _cardSel = new GUIStyle { normal = { background = _cardFg, textColor = new Color(0.10f, 0.08f, 0.06f) }, fontSize = 11, fontStyle = FontStyle.Bold, alignment = TextAnchor.LowerCenter, padding = new RectOffset(6, 6, 8, 8) };
        _perkCard = new GUIStyle { normal = { background = _perkBg, textColor = new Color(0.92f, 0.92f, 0.92f) }, fontSize = 9, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleCenter, padding = new RectOffset(4, 4, 4, 4) };
        _chipLabel = new GUIStyle { normal = { textColor = new Color(0.92f, 0.85f, 0.50f) }, fontSize = 14, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleLeft, padding = new RectOffset(8, 4, 4, 4) };
        _icon = new GUIStyle { normal = { background = _iconN, textColor = new Color(0.75f, 0.72f, 0.68f) }, hover = { background = _btnH, textColor = new Color(0.92f, 0.88f, 0.85f) }, active = { background = _btnA, textColor = new Color(1, 1, 1) }, fontSize = 15, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleCenter, margin = new RectOffset(2, 2, 2, 2) };
        _iconSel = new GUIStyle { normal = { background = _iconA, textColor = new Color(1, 1, 1) }, hover = { background = _iconA, textColor = new Color(1, 1, 1) }, active = { background = _iconA, textColor = new Color(1, 1, 1) }, fontSize = 15, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleCenter, margin = new RectOffset(2, 2, 2, 2) };
        _btn = new GUIStyle { normal = { background = _btnN, textColor = new Color(0.82f, 0.78f, 0.72f) }, hover = { background = _btnH, textColor = new Color(0.95f, 0.92f, 0.88f) }, active = { background = _btnA, textColor = new Color(1, 1, 1) }, fontSize = 13, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleCenter, padding = new RectOffset(14, 14, 8, 8), fixedHeight = 34 };
        _cardText = new GUIStyle { normal = { textColor = new Color(0.92f, 0.92f, 0.92f) }, fontSize = 11, fontStyle = FontStyle.Bold, alignment = TextAnchor.LowerCenter, padding = new RectOffset(6, 6, 8, 8) };
        _cardSelText = new GUIStyle { normal = { textColor = new Color(0.10f, 0.08f, 0.06f) }, fontSize = 11, fontStyle = FontStyle.Bold, alignment = TextAnchor.LowerCenter, padding = new RectOffset(6, 6, 8, 8) };
        ApplyScale(Screen.height / 1080f);
    }

    void OnDestroy() { foreach (var t in new[] { _felt, _panelBg, _btnN, _btnH, _btnA, _iconN, _iconA, _cardBg, _cardFg, _perkBg, _chipBg, _goldLine }) if (t != null) Object.Destroy(t); }

    void OnGUI()
    {
        if (UIActive.current != UIActive.Screen.Loadout) return;
        if (!_wasActive) { _wasActive = true; var c = FindFirstObjectByType<LobbyCameraController>(); if (c != null) c.MoveToInventory(); }
        float s = Screen.height / 1080f;
        if (Mathf.Abs(s - _lastS) > 0.001f) { _lastS = s; ApplyScale(s); }

        DrawRail(s);
        DrawPanel(s);
        DrawBot(s);
    }

    void DrawRail(float s)
    {
        float sz = 40 * s, gap = 6 * s, x = 6 * s;
        float total = _icons.Length * (sz + gap);
        float sy = Screen.height / 2f - total / 2f;
        GUILayout.BeginArea(new Rect(x, sy, sz + 8 * s, total));
        for (int i = 0; i < _icons.Length; i++)
        {
            var st = i == _sel ? _iconSel : _icon;
            if (GUILayout.Button(_icons[i], st, GUILayout.Width(sz), GUILayout.Height(sz))) _sel = i;
            GUILayout.Space(gap);
        }
        GUILayout.EndArea();
    }

    void DrawPanel(float s)
    {
        float px = 54 * s, py = 8 * s, pw = Screen.width - px - 8 * s, ph = Screen.height - 60 * s;
        GUI.DrawTexture(new Rect(px, py, pw, ph), _felt, ScaleMode.StretchToFill);
        UIHelper.DrawBorder(new Rect(px, py, pw, ph), new Color(0.75f, 0.62f, 0.25f, 0.20f), 1);
        GUI.DrawTexture(new Rect(px, py, pw, 2 * s), _goldLine, ScaleMode.StretchToFill);

        GUILayout.BeginArea(new Rect(px + 8 * s, py + 10 * s, pw - 16 * s, ph - 16 * s));
        _scroll = GUILayout.BeginScrollView(_scroll, false, true);

        switch (_sel)
        {
            case 0: DrawInventory(s); break;
            case 1: DrawLoadout(s); break;
            case 2: DrawChars(s); break;
            case 3: DrawProfile(s); break;
            case 4: GotoStore(); break;
        }

        GUILayout.EndScrollView();
        GUILayout.EndArea();
    }

    void GotoStore() { _sel = 0; _wasActive = false; var c = FindFirstObjectByType<LobbyCameraController>(); if (c != null) c.MoveToBase(); UIActive.current = UIActive.Screen.MainMenu; }

    void DrawChars(float s)
    {
        bool killer = UIActive.loadoutIsKiller;
        var role = killer ? CharacterRole.Killer : CharacterRole.Survivor;
        GUILayout.Label(killer ? "\u2660  KILLERS" : "\u2665  SURVIVORS", _header);
        GUILayout.Space(6 * s);

        var catalog = killer
            ? (IList)(LobbyManager.Instance?.availableKillers ?? new List<KillerData>())
            : (IList)(LobbyManager.Instance?.availableSurvivors ?? new List<SurvivorData>());

        if (catalog.Count == 0) { GUILayout.Label("No characters available.", _label); return; }

        var inv = PlayerInventory.Instance;
        var ownedList = killer ? inv?.ownedKillers ?? new List<string>() : inv?.ownedSurvivors ?? new List<string>();
        int ownedCount = 0;
        foreach (CharacterData cd in catalog) { if (ownedList.Contains(cd.characterName)) ownedCount++; }
        GUILayout.Label($"{ownedCount} / {catalog.Count} owned", _section);

        float cw = 150 * s, ch = 200 * s, gap = 14 * s;
        int perRow = Mathf.Max(1, (int)((Screen.width - 100 * s) / (cw + gap)));
        var loadout = PlayerLoadout.Instance;
        string equipped = loadout != null ? loadout.GetLoadout(role).characterName : "";

        Rect lr = GUILayoutUtility.GetLastRect();
        float baseY = lr.yMax + gap;
        for (int i = 0; i < catalog.Count; i++)
        {
            var cd = catalog[i] as CharacterData;
            if (cd == null) continue;
            int row = i / perRow, col = i % perRow;
            float rx = col * (cw + gap), ry = row * (ch + gap) + baseY;
            bool selected = cd.characterName == equipped;
            bool owned = ownedList.Contains(cd.characterName);

            var bg = new Rect(rx, ry, cw, ch);

            if (selected) GUI.DrawTexture(bg, _cardFg);
            else if (!owned) { var prev = GUI.color; GUI.color = new Color(0.5f, 0.5f, 0.5f, 0.6f); GUI.DrawTexture(bg, _cardBg); GUI.color = prev; }
            else GUI.DrawTexture(bg, _cardBg);
            if (cd.portrait != null)
                GUI.DrawTexture(new Rect(rx + 8 * s, ry + 8 * s, cw - 16 * s, ch - 55 * s), cd.portrait.texture, ScaleMode.ScaleToFit);

            GUI.Label(new Rect(rx, ry + ch - 28 * s, cw, 28 * s),
                cd.characterName,
                selected ? _cardSelText : _cardText);
            if (GUI.Button(bg, GUIContent.none, GUIStyle.none))
            {
                if (!selected && loadout != null)
                {
                    loadout.EquipCharacter(role, cd.characterName);
                    LobbyManager.Instance?.SendSelectCharacter(i);
                }
            }
        }
        GUILayout.Space(baseY + ((catalog.Count - 1) / perRow + 1) * (ch + gap));
    }

    void DrawLoadout(float s)
    {
        var loadout = PlayerLoadout.Instance;
        var inv = PlayerInventory.Instance;
        GUILayout.Label("LOADOUT", _header);
        GUILayout.Space(6 * s);
        if (loadout == null) { GUILayout.Label("No loadout data.", _label); return; }

        bool killer = UIActive.loadoutIsKiller;
        var role = killer ? CharacterRole.Killer : CharacterRole.Survivor;
        var slot = loadout.GetLoadout(role);

        var chars = killer
            ? (IList)(LobbyManager.Instance?.availableKillers ?? new List<KillerData>())
            : (IList)(LobbyManager.Instance?.availableSurvivors ?? new List<SurvivorData>());

        CharacterData equippedChar = null;
        foreach (CharacterData cd in chars) { if (cd.characterName == slot.characterName) { equippedChar = cd; break; } }

        float cardW = 140 * s, cardH = 180 * s;
        float itemW = 110 * s, itemH = 130 * s;

        GUILayout.BeginHorizontal();
        // char card
        GUILayout.BeginVertical(GUILayout.Width(cardW), GUILayout.Height(cardH));
        Rect cr = GUILayoutUtility.GetRect(cardW, cardH);
        if (equippedChar != null && equippedChar.portrait != null)
            GUI.DrawTexture(new Rect(cr.x + 6*s, cr.y + 6*s, cardW-12*s, cardH-45*s), equippedChar.portrait.texture, ScaleMode.ScaleToFit);
        GUI.Label(new Rect(cr.x, cr.y+cardH-30*s, cardW, 30*s), slot.characterName, _cardSel);
        GUILayout.EndVertical();
        GUILayout.Space(12*s);
        // item card (survivor only)
        if (!killer)
        {
            var itemData = FindItem(slot.itemName);
            GUILayout.BeginVertical(GUILayout.Width(itemW), GUILayout.Height(itemH));
            Rect ir = GUILayoutUtility.GetRect(itemW, itemH);
            if (itemData != null && itemData.icon != null)
                GUI.DrawTexture(new Rect(ir.x+6*s, ir.y+6*s, itemW-12*s, itemH-45*s), itemData.icon.texture, ScaleMode.ScaleToFit);
            GUI.Label(new Rect(ir.x, ir.y+itemH-25*s, itemW, 25*s), slot.itemName, _perkCard);
            GUILayout.EndVertical();
            GUILayout.Space(16*s);
        }
        // currency chips
        GUILayout.BeginVertical();
        GUILayout.Label("\u25C6  CHIPS", _section);
        GUILayout.Space(4*s);
        GUILayout.Label($"\u25C6 {inv?.bloodpoints ?? 0:N0} BP", _chipLabel);
        GUILayout.Label($"\u2605 {inv?.shards ?? 0:N0}", _chipLabel);
        GUILayout.EndVertical();
        GUILayout.FlexibleSpace();
        GUILayout.EndHorizontal();
        // perk chips
        GUILayout.Space(10*s);
        GUILayout.Label("PERKS", _section);
        GUILayout.Space(4*s);
        GUILayout.BeginHorizontal();
        for (int i = 0; i < slot.perkNames.Length; i++)
        {
            string p = string.IsNullOrEmpty(slot.perkNames[i]) ? "empty" : slot.perkNames[i];
            GUILayout.Label(p, _perkCard, GUILayout.Width(110*s), GUILayout.Height(28*s));
            GUILayout.Space(8*s);
        }
        GUILayout.FlexibleSpace();
        GUILayout.EndHorizontal();
        GUILayout.Space(20*s);
    }

    ItemData FindItem(string name)
    {
        if (string.IsNullOrEmpty(name)) return null;
        foreach (var it in LobbyManager.Instance?.availableItems ?? new List<ItemData>())
            if (it.itemName == name) return it;
        return null;
    }

    void DrawInventory(float s)
    {
        var inv = PlayerInventory.Instance;
        GUILayout.Label("INVENTORY", _header);
        GUILayout.Space(4 * s);
        bool killer = UIActive.loadoutIsKiller;
        var role = killer ? CharacterRole.Killer : CharacterRole.Survivor;
        if (!killer)
            DrawOwnedGrid(s, LobbyManager.Instance?.availableItems, inv?.ownedItems ?? new List<string>(), "Items");
        var rolePerks = (LobbyManager.Instance?.availablePerks ?? new List<PerkData>())
            .FindAll(p => p.CanEquip(role));
        DrawOwnedGrid(s, rolePerks, inv?.ownedPerks ?? new List<string>(), "Perks");
        GUILayout.Space(10 * s);
        var skins = LobbyManager.Instance?.availableSkins ?? new List<SkinData>();
        if (skins.Count > 0) DrawOwnedGrid(s, skins, inv?.ownedSkins ?? new List<string>(), "Skins");
    }

    void DrawOwnedGrid<T>(float s, List<T> all, List<string> ownedNames, string label) where T : ScriptableObject
    {
        var owned = new List<T>();
        foreach (var item in all ?? new List<T>())
        {
            string n = item is ItemData it ? it.itemName : item.name;
            if (ownedNames.Contains(n)) owned.Add(item);
        }
        GUILayout.Label($"{label}  ({owned.Count})", _section);
        if (owned.Count == 0) { GUILayout.Label("None yet.", _label); return; }
        float cw = 110 * s, ch = 140 * s, gap = 10 * s;
        int perRow = Mathf.Max(1, (int)((Screen.width - 100 * s) / (cw + gap)));
        Rect lr = GUILayoutUtility.GetLastRect();
        float baseY = lr.yMax + gap;
        for (int i = 0; i < owned.Count; i++)
        {
            int row = i / perRow, col = i % perRow;
            float rx = col * (cw + gap), ry = row * (ch + gap) + baseY;
            var bg = new Rect(rx, ry, cw, ch);

            GUI.DrawTexture(bg, _cardFg);
            Sprite spr = owned[i] is ItemData it2 ? it2.icon : owned[i] is PerkData pk ? pk.icon : null;
            if (spr != null)
                GUI.DrawTexture(new Rect(rx + 6 * s, ry + 6 * s, cw - 12 * s, ch - 45 * s), spr.texture, ScaleMode.ScaleToFit);

            GUI.Label(new Rect(rx, ry + ch - 22 * s, cw, 22 * s), owned[i].name, _cardSelText);
            if (GUI.Button(bg, GUIContent.none, GUIStyle.none))
            {
                if (owned[i] is ItemData it)
                {
                    var loadout = PlayerLoadout.Instance;
                    if (loadout != null) loadout.EquipItem(UIActive.loadoutIsKiller ? CharacterRole.Killer : CharacterRole.Survivor, it.itemName);
                }
            }
        }
        GUILayout.Space(baseY + ((owned.Count - 1) / perRow + 1) * (ch + gap));
    }

    void DrawProfile(float s)
    {
        var inv = PlayerInventory.Instance;
        GUILayout.Label("PROFILE", _header);
        GUILayout.Space(6 * s);
        GUILayout.Label($"\u25C6  Bloodpoints:  {inv?.bloodpoints ?? 0:N0}", _player);
        GUILayout.Label($"\u2605  Shards:       {inv?.shards ?? 0:N0}", _player);
        GUILayout.Space(8 * s);
        int owned = (inv?.ownedKillers.Count ?? 0) + (inv?.ownedSurvivors.Count ?? 0);
        GUILayout.Label($"Characters:  {owned}", _player);
        GUILayout.Label($"Items:       {inv?.ownedItems.Count ?? 0}", _player);
        GUILayout.Label($"Perks:       {inv?.ownedPerks.Count ?? 0}", _player);
    }

    void DrawBot(float s)
    {
        float bh = 46 * s;
        var br = new Rect(0, Screen.height - bh, Screen.width, bh);
        GUI.DrawTexture(br, _panelBg, ScaleMode.StretchToFill);
        UIHelper.DrawBorder(br, new Color(0.75f, 0.62f, 0.25f, 0.20f), 1);
        GUILayout.BeginArea(new Rect(16 * s, Screen.height - bh, Screen.width - 32 * s, bh));
        GUILayout.BeginHorizontal();
        if (GUILayout.Button("\u25C0  BACK", _btn, GUILayout.Width(120 * s)))
        { _wasActive = false; var c = FindFirstObjectByType<LobbyCameraController>(); if (c != null) c.MoveToBase(); UIActive.current = UIActive.Screen.MainMenu; }
        GUILayout.FlexibleSpace();
        if (GUILayout.Button("READY", _btn, GUILayout.Width(120 * s)))
            LobbyManager.Instance?.SendToggleReady();
        GUILayout.EndHorizontal();
        GUILayout.EndArea();
    }

    void ApplyScale(float s)
    {
        int si(int v) => Mathf.RoundToInt(v * s);
        _header.fontSize = si(16); _header.padding = new RectOffset(si(8), si(4), si(10), si(6));
        _section.fontSize = si(13); _section.padding = new RectOffset(si(8), si(4), si(8), si(4));
        _label.fontSize = si(12); _label.padding = new RectOffset(si(8), si(4), si(4), si(4));
        _player.fontSize = si(13); _player.padding = new RectOffset(si(8), si(4), si(4), si(4));
        _card.fontSize = si(11); _card.padding = new RectOffset(si(6), si(6), si(8), si(8));
        _cardSel.fontSize = si(11); _cardSel.padding = new RectOffset(si(6), si(6), si(8), si(8));
        _perkCard.fontSize = si(9); _perkCard.padding = new RectOffset(si(4), si(4), si(4), si(4));
        _chipLabel.fontSize = si(14); _chipLabel.padding = new RectOffset(si(8), si(4), si(4), si(4));
        _icon.fontSize = si(15); _icon.margin = new RectOffset(si(2), si(2), si(2), si(2));
        _iconSel.fontSize = si(15); _iconSel.margin = new RectOffset(si(2), si(2), si(2), si(2));
        _btn.fontSize = si(13); _btn.padding = new RectOffset(si(14), si(14), si(8), si(8)); _btn.fixedHeight = si(34);
        _cardText.fontSize = si(11); _cardText.padding = new RectOffset(si(6), si(6), si(8), si(8));
        _cardSelText.fontSize = si(11); _cardSelText.padding = new RectOffset(si(6), si(6), si(8), si(8));
    }
}
