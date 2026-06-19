using UnityEngine;

[CreateAssetMenu(menuName = "Voidbound/Survivor", fileName = "NewSurvivor")]
public class SurvivorData : CharacterData
{
    [Header("Survivor Stats")]
    public float walkSpeed = 4f;
    public float sprintSpeed = 6f;
    public float crouchSpeed = 2f;
    public float injuredSpeedMultiplier = 0.85f;

    [Header("Interaction Speeds")]
    [Range(0.5f, 2f)] public float repairSpeedMultiplier = 1f;
    [Range(0.5f, 2f)] public float healSpeedMultiplier = 1f;
    [Range(0.5f, 2f)] public float unhookSpeedMultiplier = 1f;

    [Header("Sounds")]
    public AudioClip hurtSound;
    public AudioClip sacrificeSound;
}
