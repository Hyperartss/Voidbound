using UnityEngine;

[CreateAssetMenu(menuName = "Voidbound/Survivor", fileName = "NewSurvivor")]
public class SurvivorData : CharacterData
{
    [Header("Survivor Stats")]
    [Tooltip("Movement speed in units/sec while walking normally")]
    public float walkSpeed = 4f;
    [Tooltip("Movement speed in units/sec while sprinting")]
    public float sprintSpeed = 6f;
    [Tooltip("Movement speed in units/sec while crouching")]
    public float crouchSpeed = 2f;
    [Tooltip("Speed multiplier when injured (e.g. 0.85 = 15% slower)")]
    public float injuredSpeedMultiplier = 0.85f;

    [Header("Interaction Speeds")]
    [Tooltip("Multiplier to generator repair speed (1.0 = normal)"), Range(0.5f, 2f)]
    public float repairSpeedMultiplier = 1f;
    [Tooltip("Multiplier to healing speed (1.0 = normal)"), Range(0.5f, 2f)]
    public float healSpeedMultiplier = 1f;
    [Tooltip("Multiplier to unhook speed (1.0 = normal)"), Range(0.5f, 2f)]
    public float unhookSpeedMultiplier = 1f;

    [Header("Sounds")]
    [Tooltip("Sound played when this survivor takes damage")]
    public AudioClip hurtSound;
    [Tooltip("Sound played when this survivor is sacrificed/killed")]
    public AudioClip sacrificeSound;
}
