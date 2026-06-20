using Unity.Netcode;
using UnityEngine;

public class LobbyBootstrapper : MonoBehaviour
{
    void Awake()
    {
        var nm = GetComponent<NetworkManager>();

        if (GetComponent<NetworkManagerPersist>() == null)
        {
            var persist = gameObject.AddComponent<NetworkManagerPersist>();
            Debug.Log("[LobbyBootstrapper] Added NetworkManagerPersist.");
        }

        if (GetComponent<LobbyStartHandler>() == null)
        {
            gameObject.AddComponent<LobbyStartHandler>();
        }

        if (FindFirstObjectByType<LobbyManager>() == null)
        {
            var lmObj = new GameObject("LobbyManager");
            lmObj.AddComponent<LobbyManager>();
            Debug.Log("[LobbyBootstrapper] Created LobbyManager.");
        }

        if (FindFirstObjectByType<LobbyUI>() == null)
        {
            var uiObj = new GameObject("LobbyUI");
            uiObj.AddComponent<LobbyUI>();
            uiObj.AddComponent<StoreUI>();
            uiObj.AddComponent<LoadoutUI>();
            Debug.Log("[LobbyBootstrapper] Created LobbyUI + StoreUI + LoadoutUI.");
        }

        var cam = FindFirstObjectByType<Camera>();
        if (cam != null)
        {
            cam.tag = "MainCamera";
            var cc = cam.GetComponent<LobbyCameraController>();
            if (cc == null)
                cc = cam.gameObject.AddComponent<LobbyCameraController>();

            var find = new System.Collections.Generic.Dictionary<string, Transform>
            {
                { "CamPos1", null }, { "CamPos2", null }, { "CamPos3", null }
            };
            foreach (var go in Resources.FindObjectsOfTypeAll<Transform>())
            {
                if (find.ContainsKey(go.name))
                    find[go.name] = go;
            }
            cc.targetShop = find["CamPos1"];
            cc.targetInventory = find["CamPos2"];
            cc.targetBase = find["CamPos3"];
        }
    }
}
