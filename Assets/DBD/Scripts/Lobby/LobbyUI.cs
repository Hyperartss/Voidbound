using UnityEngine;

public class LobbyUI : MonoBehaviour
{
    private Texture2D _whiteTex, _panelBg, _btnNormal, _btnHover, _btnActive,
                      _subNormal, _subHover, _subActive, _subSelectedBg,
                      _readyBg, _readyHov, _readyAct, _notReadyBg;
    private GUIStyle _playStyle, _subStyle, _subSelectedStyle, _bottomBtnStyle, _statusStyle,
                     _queueHeaderStyle, _leaveStyle, _readyStyle, _notReadyStyle, _playerStyle;
    private int _selectedSubItem = -1;
    private bool _navExpanded = true;
    private bool _inQueue;
    private int _myRole; // 0=Killer, 1=Survivor
    private bool _localReady;

    void Awake()
    {
        _whiteTex = new Texture2D(1, 1);
        _whiteTex.SetPixel(0, 0, Color.white);
        _whiteTex.Apply();

        _panelBg = MakeTex(new Color(0, 0, 0, 0.38f));
        _btnNormal = MakeTex(new Color(0.12f, 0.12f, 0.12f, 0.5f));
        _btnHover = MakeTex(new Color(0.22f, 0.22f, 0.22f, 0.6f));
        _btnActive = MakeTex(new Color(0.30f, 0.30f, 0.30f, 0.7f));
        _subNormal = MakeTex(new Color(0.08f, 0.08f, 0.08f, 0.4f));
        _subHover = MakeTex(new Color(0.18f, 0.18f, 0.18f, 0.55f));
        _subActive = MakeTex(new Color(0.28f, 0.28f, 0.28f, 0.65f));
        _subSelectedBg = MakeTex(new Color(0.35f, 0.35f, 0.35f, 0.75f));
        _readyBg = MakeTex(new Color(0.15f, 0.40f, 0.15f, 0.75f));
        _readyHov = MakeTex(new Color(0.20f, 0.55f, 0.20f, 0.85f));
        _readyAct = MakeTex(new Color(0.10f, 0.30f, 0.10f, 0.9f));
        _notReadyBg = MakeTex(new Color(0.40f, 0.15f, 0.15f, 0.75f));

        _playStyle = new GUIStyle
        {
            normal = { background = _btnActive, textColor = new Color(0.95f, 0.95f, 0.95f) },
            hover = { background = _btnHover, textColor = new Color(1, 1, 1) },
            active = { background = _btnActive, textColor = new Color(1, 1, 1) },
            fontSize = 15, fontStyle = FontStyle.Bold,
            alignment = TextAnchor.MiddleLeft,
            padding = new RectOffset(16, 12, 10, 10),
            stretchWidth = true, fixedHeight = 40
        };
        _subSelectedStyle = new GUIStyle
        {
            normal = { background = _subSelectedBg, textColor = new Color(1, 1, 1) },
            hover = { background = _subSelectedBg, textColor = new Color(1, 1, 1) },
            active = { background = _subSelectedBg, textColor = new Color(1, 1, 1) },
            fontSize = 14, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleLeft,
            padding = new RectOffset(30, 8, 8, 8), stretchWidth = true, fixedHeight = 36
        };
        _subStyle = new GUIStyle
        {
            normal = { background = _subNormal, textColor = new Color(0.82f, 0.82f, 0.82f) },
            hover = { background = _subHover, textColor = new Color(0.97f, 0.97f, 0.97f) },
            active = { background = _subActive, textColor = new Color(1, 1, 1) },
            fontSize = 14, alignment = TextAnchor.MiddleLeft,
            padding = new RectOffset(30, 8, 8, 8), stretchWidth = true, fixedHeight = 36
        };
        _bottomBtnStyle = new GUIStyle
        {
            normal = { background = _btnNormal, textColor = new Color(0.80f, 0.80f, 0.80f) },
            hover = { background = _btnHover, textColor = new Color(0.97f, 0.97f, 0.97f) },
            active = { background = _btnActive, textColor = new Color(1, 1, 1) },
            fontSize = 13, fontStyle = FontStyle.Bold,
            alignment = TextAnchor.MiddleCenter,
            padding = new RectOffset(10, 10, 10, 10), stretchWidth = true, fixedHeight = 38
        };
        _statusStyle = new GUIStyle
        {
            normal = { textColor = new Color(0.80f, 0.80f, 0.80f) },
            fontSize = 11, fontStyle = FontStyle.Bold, alignment = TextAnchor.UpperRight,
            richText = true
        };
        _queueHeaderStyle = new GUIStyle
        {
            normal = { textColor = new Color(0.95f, 0.95f, 0.95f) },
            fontSize = 14, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleLeft,
            padding = new RectOffset(16, 8, 10, 4)
        };
        _leaveStyle = new GUIStyle
        {
            normal = { background = _btnNormal, textColor = new Color(0.7f, 0.7f, 0.7f) },
            hover = { background = _btnHover, textColor = new Color(0.95f, 0.95f, 0.95f) },
            active = { background = _btnActive, textColor = new Color(1, 1, 1) },
            fontSize = 12, alignment = TextAnchor.MiddleCenter,
            padding = new RectOffset(8, 8, 6, 6), fixedHeight = 30
        };
        _readyStyle = new GUIStyle
        {
            normal = { background = _readyBg, textColor = new Color(0.92f, 0.92f, 0.92f) },
            hover = { background = _readyHov, textColor = new Color(1, 1, 1) },
            active = { background = _readyAct, textColor = new Color(1, 1, 1) },
            fontSize = 16, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleCenter,
            padding = new RectOffset(20, 20, 14, 14), fixedHeight = 48, fixedWidth = 160
        };
        _notReadyStyle = new GUIStyle
        {
            normal = { background = _notReadyBg, textColor = new Color(0.92f, 0.92f, 0.92f) },
            hover = { background = _readyHov, textColor = new Color(1, 1, 1) },
            active = { background = _readyAct, textColor = new Color(1, 1, 1) },
            fontSize = 16, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleCenter,
            padding = new RectOffset(20, 20, 14, 14), fixedHeight = 48, fixedWidth = 160
        };
        _playerStyle = new GUIStyle
        {
            normal = { textColor = new Color(0.85f, 0.85f, 0.85f) },
            fontSize = 12, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleLeft,
            padding = new RectOffset(16, 4, 4, 4)
        };
    }

    Texture2D MakeTex(Color c)
    {
        var t = new Texture2D(1, 1);
        t.SetPixel(0, 0, c); t.Apply(); return t;
    }

    void OnDestroy()
    {
        foreach (var t in new[] { _whiteTex, _panelBg, _btnNormal, _btnHover, _btnActive,
                                  _subNormal, _subHover, _subActive, _subSelectedBg,
                                  _readyBg, _readyHov, _readyAct, _notReadyBg })
            if (t != null) Destroy(t);
    }

    void OnGUI()
    {
        if (UIActive.current != UIActive.Screen.MainMenu) return;
        float s = Screen.height / 1080f;

        Rect navRect = new Rect(0, 0, 260 * s, Screen.height);
        GUI.DrawTexture(navRect, _panelBg, ScaleMode.StretchToFill);
        GUILayout.BeginArea(navRect);
        if (_inQueue)
            DrawQueuePanel(s);
        else
            DrawNavPanel(s);
        GUILayout.EndArea();

        DrawTopRight(s);

        if (_inQueue)
            DrawReadyButton(s);
    }

    void DrawTopRight(float s)
    {
        Rect statusRect = new Rect(Screen.width - 195 * s, 8 * s, 185 * s, 50 * s);
        GUILayout.BeginArea(statusRect);
        GUILayout.Label("PUBLIC", _statusStyle);
        GUILayout.Label("TEST BUILD", _statusStyle);
        GUILayout.EndArea();
    }

    void DrawNavPanel(float s)
    {
        GUILayout.Space(20 * s);

        string playLabel = _navExpanded ? "\u25BC  PLAY" : "\u25BA  PLAY";
        if (GUILayout.Button(playLabel, _playStyle))
            _navExpanded = !_navExpanded;

        if (_navExpanded)
        {
            GUILayout.Space(3 * s);
            string[] labels = { "\u2660  KILLER", "\u2665  SURVIVOR", "\u2666  LEARN TO PLAY" };
            int?[] roles = { 0, 1, null };

            for (int i = 0; i < labels.Length; i++)
            {
                bool selected = i == _selectedSubItem;
                var style = selected ? _subSelectedStyle : _subStyle;
                if (GUILayout.Button(labels[i], style))
                {
                    _selectedSubItem = i;
                    if (roles[i].HasValue && LobbyManager.Instance != null)
                    {
                        _myRole = roles[i].Value;
                        _inQueue = true;
                        _localReady = false;
                        _navExpanded = false;
                        LobbyManager.Instance.SendSetRole(_myRole);
                    }
                    else if (i == 2)
                    {
                        UnityEngine.SceneManagement.SceneManager.LoadScene("Tutorial");
                    }
                }
            }
        }

        GUILayout.FlexibleSpace();
        GUILayout.Space(8 * s);

        if (GUILayout.Button("SHOP", _bottomBtnStyle))
        {
            MoveCameraRight();
            UIActive.current = UIActive.Screen.Store;
        }
        GUILayout.Space(4 * s);
        if (GUILayout.Button("KILLER INVENTORY", _bottomBtnStyle))
        {
            MoveCameraLeft();
            UIActive.loadoutIsKiller = true;
            UIActive.current = UIActive.Screen.Loadout;
        }
        GUILayout.Space(4 * s);
        if (GUILayout.Button("SURVIVOR INVENTORY", _bottomBtnStyle))
        {
            MoveCameraLeft();
            UIActive.loadoutIsKiller = false;
            UIActive.current = UIActive.Screen.Loadout;
        }

        GUILayout.Space(20 * s);
    }

    void DrawQueuePanel(float s)
    {
        GUILayout.Space(20 * s);
        string roleStr = _myRole == 0 ? "KILLER" : "SURVIVOR";
        GUILayout.Label("\u25C9  IN QUEUE", _queueHeaderStyle);
        GUILayout.Label(roleStr, _playerStyle);
        GUILayout.Space(12 * s);

        var lm = LobbyManager.Instance;
        int count = lm != null ? lm.GetPlayerCount() : 0;
        GUILayout.Label($"Players: {count}", _playerStyle);
        GUILayout.Space(6 * s);

        GUILayout.FlexibleSpace();
        GUILayout.Space(8 * s);

        if (GUILayout.Button("LEAVE QUEUE", _leaveStyle))
        {
            _inQueue = false;
            _localReady = false;
            _selectedSubItem = -1;
        }
        GUILayout.Space(20 * s);
    }

    void DrawReadyButton(float s)
    {
        float btnW = 160 * s, btnH = 48 * s;
        float x = Screen.width - btnW - 20 * s;
        float y = Screen.height - btnH - 20 * s;

        var style = _localReady ? _notReadyStyle : _readyStyle;
        string label = _localReady ? "NOT READY" : "READY";

        if (GUI.Button(new Rect(x, y, btnW, btnH), label, style))
        {
            _localReady = !_localReady;
            LobbyManager.Instance?.SendToggleReady();
        }
    }

    static void MoveCameraRight()
    {
        var cam = FindFirstObjectByType<LobbyCameraController>();
        if (cam != null) cam.MoveToShop();
    }

    static void MoveCameraLeft()
    {
        var cam = FindFirstObjectByType<LobbyCameraController>();
        if (cam != null) cam.MoveToInventory();
    }

    static void MoveCameraBase()
    {
        var cam = FindFirstObjectByType<LobbyCameraController>();
        if (cam != null) cam.MoveToBase();
    }
}