using System.Collections.Generic;
using Unity.Netcode;
using UnityEngine;

public class GameManager : NetworkBehaviour
{
    public static GameManager Instance { get; private set; }

    [Header("Win Conditions")]
    public int generatorsNeededToEscape = 5;

    public NetworkVariable<int> generatorsRepaired = new NetworkVariable<int>(
        0, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<bool> exitGatesOpen = new NetworkVariable<bool>(
        false, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<GamePhase> currentPhase = new NetworkVariable<GamePhase>(
        GamePhase.Playing, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public enum GamePhase { Playing, ExitOpen, Ended }

    private List<HookController> allHooks = new List<HookController>();
    private int survivorsEscaped = 0;
    private int totalSurvivors = 0;
    private int survivorsDead = 0;

    void Awake()
    {
        if (Instance != null) { Destroy(gameObject); return; }
        Instance = this;
    }

    public override void OnNetworkSpawn()
    {
        generatorsRepaired.OnValueChanged += OnGeneratorsRepairedChanged;
        exitGatesOpen.OnValueChanged += OnExitGatesChanged;
        currentPhase.OnValueChanged += OnPhaseChanged;
    }

    public override void OnNetworkDespawn()
    {
        generatorsRepaired.OnValueChanged -= OnGeneratorsRepairedChanged;
        exitGatesOpen.OnValueChanged -= OnExitGatesChanged;
        currentPhase.OnValueChanged -= OnPhaseChanged;
    }

    void OnGeneratorsRepairedChanged(int prev, int next)
        => Debug.Log($"[GameManager] Generators repaired: {next}/{generatorsNeededToEscape}");

    void OnExitGatesChanged(bool prev, bool next)
    { if (next) Debug.Log("[GameManager] EXIT GATES ARE POWERED!"); }

    void OnPhaseChanged(GamePhase prev, GamePhase next)
        => Debug.Log($"[GameManager] Phase changed: {prev} -> {next}");

    public void RegisterHook(HookController hook)
    {
        if (!allHooks.Contains(hook))
            allHooks.Add(hook);
    }

    public void RegisterSurvivor()
    {
        if (!IsServer) return;
        totalSurvivors++;
    }

    [ServerRpc(RequireOwnership = false)]
    public void ReportGeneratorRepairedServerRpc()
    {
        if (!IsServer) return;
        generatorsRepaired.Value++;

        if (generatorsRepaired.Value >= generatorsNeededToEscape)
        {
            exitGatesOpen.Value = true;
            currentPhase.Value = GamePhase.ExitOpen;
        }
    }

    public void SurvivorEscaped(ulong clientId)
    {
        if (!IsServer) return;
        survivorsEscaped++;
        Debug.Log($"[GameManager] Survivor {clientId} escaped! ({survivorsEscaped}/{totalSurvivors})");
        CheckEndConditions();
    }

    public void SurvivorDied()
    {
        if (!IsServer) return;
        survivorsDead++;
        Debug.Log($"[GameManager] A survivor was sacrificed. ({survivorsDead}/{totalSurvivors})");
        CheckEndConditions();
    }

    void CheckEndConditions()
    {
        if (survivorsEscaped + survivorsDead >= totalSurvivors)
        {
            currentPhase.Value = GamePhase.Ended;
            bool survivorsWin = survivorsEscaped > survivorsDead;
            GameEndedClientRpc(survivorsWin, survivorsEscaped, survivorsDead);
        }
    }

    [ClientRpc]
    void GameEndedClientRpc(bool survivorsWin, int escaped, int dead)
    {
        Debug.Log(survivorsWin
            ? $"[GameManager] Survivors Win! {escaped} escaped, {dead} dead."
            : $"[GameManager] Killer Wins! {escaped} escaped, {dead} sacrificed.");
    }
}