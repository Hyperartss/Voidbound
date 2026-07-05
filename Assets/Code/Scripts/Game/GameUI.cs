using UnityEngine;

public class GameUI : MonoBehaviour
{
    private Texture2D _whiteTex, _panelBg, _pillBg, _slotBg;

    private GUIStyle _counterStyle, _playerNameStyle, _playerDeadStyle,
                     _slotStyle, _logoStyle, _taglineStyle;

    private string[] _playerNames = { "You", "Claudette_01", "Meg_02", "Jake_03" };
    private bool[] _playerDead = { false, true, false, false };
    private string _localItem = "KEY";
    private string _localAddon = "AMULET";
    private string[] _localPerks = { "FACE", "HAND", "CUFF", "GLYPH" };
    private float _lastS;

    void Awake()
    {
        _whiteTex = new Texture2D(1, 1);
        _whiteTex.SetPixel(0, 0, Color.white);
        _whiteTex.Apply();

        _panelBg = MakeTex(new Color(0, 0, 0, 0.35f));
        _pillBg = MakeTex(new Color(0, 0, 0, 0.55f));
        _slotBg = MakeTex(new Color(0.12f, 0.08f, 0.15f, 0.7f));

        _logoStyle = new GUIStyle
        {
            normal = { textColor = new Color(0.9f, 0.9f, 0.9f) },
            fontSize = 32, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleCenter
        };
        _taglineStyle = new GUIStyle
        {
            normal = { textColor = new Color(0.6f, 0.6f, 0.6f) },
            fontSize = 14, alignment = TextAnchor.MiddleCenter
        };
        _counterStyle = new GUIStyle
        {
            normal = { background = _pillBg, textColor = new Color(0.9f, 0.9f, 0.9f) },
            fontSize = 13, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleCenter,
            padding = new RectOffset(14, 14, 4, 4)
        };
        _playerNameStyle = new GUIStyle
        {
            normal = { textColor = new Color(0.82f, 0.82f, 0.82f) },
            fontSize = 12, alignment = TextAnchor.MiddleLeft, padding = new RectOffset(8, 4, 2, 2)
        };
        _playerDeadStyle = new GUIStyle
        {
            normal = { textColor = new Color(0.7f, 0.15f, 0.15f) },
            fontSize = 12, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleLeft,
            padding = new RectOffset(8, 4, 2, 2)
        };
        _slotStyle = new GUIStyle
        {
            normal = { background = _slotBg, textColor = new Color(0.9f, 0.9f, 0.9f) },
            fontSize = 10, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleCenter
        };
        ApplyScale(Screen.height / 1080f);
    }

    Texture2D MakeTex(Color c)
    {
        var t = new Texture2D(1, 1);
        t.SetPixel(0, 0, c); t.Apply(); return t;
    }

    void OnDestroy()
    {
        foreach (var t in new[] { _whiteTex, _panelBg, _pillBg, _slotBg })
            if (t != null) Destroy(t);
    }

    void OnGUI()
    {
        float s = Screen.height / 1080f;
        if (Mathf.Abs(s - _lastS) > 0.001f) { _lastS = s; ApplyScale(s); }

        // ── Center logo ──
        Rect logoRect = new Rect(Screen.width / 2f - 300 * s, Screen.height / 2f - 220 * s, 600 * s, 440 * s);
        GUILayout.BeginArea(logoRect);
        GUILayout.FlexibleSpace();
        GUILayout.Label("VOIDBOUND", _logoStyle);
        GUILayout.Space(6 * s);
        GUILayout.Label("asylum of the damned", _taglineStyle);
        GUILayout.Space(16 * s);
        var silRect = GUILayoutUtility.GetRect(120 * s, 200 * s);
        var prev = GUI.color;
        GUI.color = new Color(0.08f, 0.08f, 0.10f, 0.5f);
        GUI.DrawTexture(silRect, _whiteTex, ScaleMode.StretchToFill);
        GUI.color = prev;
        GUILayout.FlexibleSpace();
        GUILayout.EndArea();

        // ── Top center counter ──
        Rect counterRect = new Rect(Screen.width / 2f - 80 * s, 12 * s, 160 * s, 28 * s);
        GUILayout.BeginArea(counterRect);
        GUILayout.Label("3  \u25C6  REMAINING", _counterStyle);
        GUILayout.EndArea();

        // ── Top left player list ──
        Rect listRect = new Rect(16 * s, 16 * s, 200 * s, 260 * s);
        GUI.DrawTexture(listRect, _panelBg, ScaleMode.StretchToFill);
        GUILayout.BeginArea(listRect);
        DrawPlayerList(s);
        GUILayout.EndArea();

        // ── Bottom left item tray ──
        Rect itemRect = new Rect(16 * s, Screen.height - 80 * s, 160 * s, 72 * s);
        GUI.DrawTexture(itemRect, _panelBg, ScaleMode.StretchToFill);
        GUILayout.BeginArea(itemRect);
        DrawItemTray(s);
        GUILayout.EndArea();

        // ── Bottom right perk grid ──
        Rect perkRect = new Rect(Screen.width - 164 * s, Screen.height - 164 * s, 148 * s, 148 * s);
        GUI.DrawTexture(perkRect, _panelBg, ScaleMode.StretchToFill);
        GUILayout.BeginArea(perkRect);
        DrawPerkGrid(s);
        GUILayout.EndArea();
    }

    void DrawPlayerList(float s)
    {
        GUILayout.Space(8 * s);
        for (int i = 0; i < _playerNames.Length; i++)
        {
            GUILayout.BeginHorizontal();
            GUILayout.Space(8 * s);
            var portRect = GUILayoutUtility.GetRect(28 * s, 28 * s);
            var prev = GUI.color;
            GUI.color = new Color(0.2f, 0.2f, 0.2f, 0.8f);
            GUI.DrawTexture(portRect, _whiteTex, ScaleMode.StretchToFill);
            GUI.color = prev;
            GUILayout.Space(6 * s);
            var style = _playerDead[i] ? _playerDeadStyle : _playerNameStyle;
            GUILayout.Label(_playerNames[i], style);
            if (_playerDead[i])
            {
                GUILayout.FlexibleSpace();
                GUILayout.Label("\u2716", style);
                GUILayout.Space(8 * s);
            }
            GUILayout.EndHorizontal();
            GUILayout.Space(3 * s);
        }
    }

    void DrawItemTray(float s)
    {
        GUILayout.FlexibleSpace();
        GUILayout.BeginHorizontal();
        GUILayout.FlexibleSpace();
        DrawSlot(_localItem, s);
        GUILayout.Space(6 * s);
        DrawSlot(_localAddon, s);
        GUILayout.FlexibleSpace();
        GUILayout.EndHorizontal();
        GUILayout.FlexibleSpace();
    }

    void DrawSlot(string label, float s)
    {
        float sz = 52 * s;
        var r = GUILayoutUtility.GetRect(sz, sz);
        GUI.DrawTexture(r, _slotBg, ScaleMode.StretchToFill);
        GUI.Label(r, label, _slotStyle);
    }

    void DrawPerkGrid(float s)
    {
        float cardSize = 62 * s;
        GUILayout.FlexibleSpace();
        for (int row = 0; row < 2; row++)
        {
            GUILayout.BeginHorizontal();
            GUILayout.FlexibleSpace();
            for (int col = 0; col < 2; col++)
            {
                int idx = row * 2 + col;
                var r = GUILayoutUtility.GetRect(cardSize, cardSize);
                var prev = GUI.color;
                GUI.color = new Color(0.35f, 0.15f, 0.45f, 0.8f);
                GUI.DrawTexture(r, _whiteTex, ScaleMode.StretchToFill);
                GUI.color = prev;
                GUI.Label(r, _localPerks[idx], _slotStyle);
                GUILayout.Space(6 * s);
            }
            GUILayout.FlexibleSpace();
            GUILayout.EndHorizontal();
            GUILayout.Space(6 * s);
        }
        GUILayout.FlexibleSpace();
    }

    void ApplyScale(float s)
    {
        int si(int v) => Mathf.RoundToInt(v * s);
        _logoStyle.fontSize = si(32);
        _taglineStyle.fontSize = si(14);
        _counterStyle.fontSize = si(13); _counterStyle.padding = new RectOffset(si(14), si(14), si(4), si(4));
        _playerNameStyle.fontSize = si(12); _playerNameStyle.padding = new RectOffset(si(8), si(4), si(2), si(2));
        _playerDeadStyle.fontSize = si(12); _playerDeadStyle.padding = new RectOffset(si(8), si(4), si(2), si(2));
        _slotStyle.fontSize = si(10);
    }
}
