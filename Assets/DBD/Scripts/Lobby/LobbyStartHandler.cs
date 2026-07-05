using System.Collections.Generic;
using Unity.Netcode;
using UnityEngine;

public class LobbyStartHandler : MonoBehaviour
{
    private const string MsgStartBroadcast = "Lobby_StartBroadcast";

    public void RegisterMessageHandlers()
    {
        var cm = NetworkManager.Singleton?.CustomMessagingManager;
        if (cm == null) return;
        cm.RegisterNamedMessageHandler(MsgStartBroadcast, HandleStartBroadcast);
    }

    void HandleStartBroadcast(ulong senderId, FastBufferReader reader)
    {
        reader.ReadValueSafe(out int count);
        var selections = new Dictionary<ulong, LobbyPersistentData.PlayerConfig>();
        for (int i = 0; i < count; i++)
        {
            reader.ReadValueSafe(out ulong cid);
            reader.ReadValueSafe(out bool isKiller);
            reader.ReadValueSafe(out int charIdx);
            reader.ReadValueSafe(out string charName);
            selections[cid] = new LobbyPersistentData.PlayerConfig
            {
                IsKiller = isKiller,
                CharacterIndex = charIdx,
                CharacterName = charName
            };
        }
        LobbyPersistentData.Set(selections);
    }
}
