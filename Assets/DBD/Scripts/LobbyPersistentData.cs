using System.Collections.Generic;

/// <summary>
/// Carries lobby character-selection data across scene loads so that
/// PlayerSpawner can spawn the correct prefabs for each client.
/// Populate this before loading the game scene; clear it after use.
/// </summary>
public static class LobbyPersistentData
{
    /// <summary>Per-client configuration chosen in the lobby.</summary>
    public struct PlayerConfig
    {
        public bool   IsKiller;
        public int    CharacterIndex;
        public string CharacterName;
    }

    /// <summary>True when lobby data has been set and not yet cleared.</summary>
    public static bool HasLobbyData { get; private set; }

    /// <summary>Maps ClientId → PlayerConfig for every player in the session.</summary>
    public static Dictionary<ulong, PlayerConfig> Selections { get; private set; }
        = new Dictionary<ulong, PlayerConfig>();

    /// <summary>
    /// Call this from your lobby manager (on the host/server) right before
    /// loading the game scene to record everyone's selections.
    /// </summary>
    public static void Set(Dictionary<ulong, PlayerConfig> selections)
    {
        Selections     = selections ?? new Dictionary<ulong, PlayerConfig>();
        HasLobbyData   = Selections.Count > 0;
    }

    /// <summary>
    /// Call this once PlayerSpawner has finished spawning all players so the
    /// data doesn't accidentally bleed into a future session.
    /// </summary>
    public static void Clear()
    {
        Selections.Clear();
        HasLobbyData = false;
    }
}
