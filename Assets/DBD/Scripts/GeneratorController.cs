using System.Collections.Generic;
using Unity.Netcode;
using UnityEngine;

public class GeneratorController : NetworkBehaviour
{
    [Header("Settings")]
    public float repairTime = 80f;          // seconds to fully repair
    public float regressRate = 0.25f;       // progress lost per second when no one is repairing
    public float kickRegressAmount = 10f;   // progress lost on killer kick
    public float kickBlockDuration = 15f;   // seconds before generator can be repaired again after kick

    [Header("Network State")]
    public NetworkVariable<float> repairProgress = new NetworkVariable<float>(
        0f, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<bool> isRepaired = new NetworkVariable<bool>(
        false, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<bool> isBlocked = new NetworkVariable<bool>(
        false, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<int> repairerCount = new NetworkVariable<int>(
        0, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    private HashSet<ulong> repairingPlayers = new HashSet<ulong>();
    private float blockTimer = 0f;

    public override void OnNetworkSpawn()
    {
        repairProgress.OnValueChanged += OnRepairProgressChanged;
        isRepaired.OnValueChanged += OnIsRepairedChanged;
        isBlocked.OnValueChanged += OnIsBlockedChanged;
    }

    public override void OnNetworkDespawn()
    {
        repairProgress.OnValueChanged -= OnRepairProgressChanged;
        isRepaired.OnValueChanged -= OnIsRepairedChanged;
        isBlocked.OnValueChanged -= OnIsBlockedChanged;
    }

    void OnRepairProgressChanged(float prev, float next)
    {
        float pct = next / 100f;
        // TODO: Drive sparks/glow VFX here using pct (0–1)
        // e.g. sparkParticles.emission.rateOverTime = pct * 15f;
    }

    void OnIsRepairedChanged(bool prev, bool next)
    {
        if (next)
        {
            Debug.Log($"[Generator] {gameObject.name} fully repaired!");
            // TODO: Play completion VFX / sound
        }
    }

    void OnIsBlockedChanged(bool prev, bool next)
    {
        Debug.Log($"[Generator] {gameObject.name} blocked: {next}");
        // TODO: Play regression sparks VFX
    }

    void Update()
    {
        if (!IsServer) return;
        if (isRepaired.Value) return;

        // Count down block timer
        if (isBlocked.Value)
        {
            blockTimer -= Time.deltaTime;
            if (blockTimer <= 0f)
            {
                isBlocked.Value = false;
                blockTimer = 0f;
            }
            return; // No repair or regression while blocked
        }

        if (repairingPlayers.Count > 0)
        {
            // Multi-survivor cooperation bonus
            float bonus = 1f + (repairingPlayers.Count - 1) * 0.15f;
            float gain = (100f / repairTime) * bonus * Time.deltaTime;
            repairProgress.Value = Mathf.Min(100f, repairProgress.Value + gain);

            if (repairProgress.Value >= 100f)
                CompleteRepair();
        }
        else if (repairProgress.Value > 0f)
        {
            // Regress slowly when abandoned
            repairProgress.Value = Mathf.Max(0f, repairProgress.Value - regressRate * Time.deltaTime);
        }
    }

    void CompleteRepair()
    {
        repairProgress.Value = 100f;
        isRepaired.Value = true;
        repairingPlayers.Clear();
        repairerCount.Value = 0;

        if (GameManager.Instance != null)
            GameManager.Instance.ReportGeneratorRepairedServerRpc();

        GeneratorRepairedClientRpc();
    }

    // ────────────────────────────────────────────────────
    // Server RPCs
    // ────────────────────────────────────────────────────

    [ServerRpc(RequireOwnership = false)]
    public void StartRepairServerRpc(ulong playerId)
    {
        if (isRepaired.Value)
        {
            Debug.Log("[Generator] Already repaired, ignoring repair start.");
            return;
        }
        if (isBlocked.Value)
        {
            Debug.Log("[Generator] Blocked, cannot repair yet.");
            return;
        }

        if (repairingPlayers.Add(playerId))
        {
            repairerCount.Value = repairingPlayers.Count;
            Debug.Log($"[Generator] Player {playerId} started repairing. Total repairers: {repairerCount.Value}");
        }
    }

    [ServerRpc(RequireOwnership = false)]
    public void StopRepairServerRpc(ulong playerId)
    {
        if (repairingPlayers.Remove(playerId))
        {
            repairerCount.Value = repairingPlayers.Count;
            Debug.Log($"[Generator] Player {playerId} stopped repairing. Total repairers: {repairerCount.Value}");
        }
    }

    [ServerRpc(RequireOwnership = false)]
    public void KickServerRpc()
    {
        if (isRepaired.Value) return;

        repairProgress.Value = Mathf.Max(0f, repairProgress.Value - kickRegressAmount);
        isBlocked.Value = true;
        blockTimer = kickBlockDuration;

        // Force everyone off the generator
        repairingPlayers.Clear();
        repairerCount.Value = 0;

        KickClientRpc();
        Debug.Log($"[Generator] Kicked! Progress set to {repairProgress.Value:F1}%, blocked for {kickBlockDuration}s.");
    }

    [ClientRpc]
    void KickClientRpc()
    {
        Debug.Log("[Generator] Generator kicked by killer!");
        // TODO: Play kick VFX / sound
    }

    [ClientRpc]
    void GeneratorRepairedClientRpc()
    {
        Debug.Log("[Generator] Generator repaired! Explosion VFX here.");
        // TODO: Play completion explosion / sound
    }
}