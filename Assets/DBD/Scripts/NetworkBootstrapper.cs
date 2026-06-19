using Unity.Netcode;
using Unity.Netcode.Transports.UTP;
using UnityEngine;

/// <summary>
/// Attach this to your NetworkManager GameObject.
/// It automatically assigns UnityTransport at runtime so you
/// never have to wire it in the inspector.
/// </summary>
[RequireComponent(typeof(NetworkManager))]
[RequireComponent(typeof(UnityTransport))]
public class NetworkBootstrapper : MonoBehaviour
{
    void Awake()
    {
        var nm = GetComponent<NetworkManager>();

        // If a NetworkManager singleton already exists (e.g. Lobby NM persisted),
        // disable this NM's NetworkManager so it doesn't overwrite the singleton,
        // but keep the GameObject active so in-scene NetworkObjects register properly.
        if (NetworkManager.Singleton != null && NetworkManager.Singleton != nm)
        {
            Debug.Log("[NetworkBootstrapper] NetworkManager singleton already exists — disabling duplicate.");
            nm.enabled = false;
            return;
        }

        var transport = GetComponent<UnityTransport>();

        if (nm == null)
        {
            Debug.LogError("[NetworkBootstrapper] No NetworkManager found on this GameObject!");
            return;
        }

        if (transport == null)
        {
            Debug.LogError("[NetworkBootstrapper] No UnityTransport found — adding one automatically.");
            transport = gameObject.AddComponent<UnityTransport>();
        }

        // Force assign the transport
        nm.NetworkConfig.NetworkTransport = transport;

        // Default connection settings (localhost for testing)
        transport.SetConnectionData("127.0.0.1", 7777);

        Debug.Log("[NetworkBootstrapper] Transport assigned successfully. Ready to host or join.");
    }
}