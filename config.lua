-- config.lua - Place this file in the same directory as your main script
local SM = SM

-- Main Settings Tab
SM:AddTab("Main Settings")
SM:Dropdown("Difficulty", "difficulty", {"Beginner", "Medium", "Hard", "Elite"}, "Beginner")
SM:Checkbox("Use Altar (Refill Prayer)", "useAltar", true)
SM:Checkbox("Use Surge", "useSurge", false)
SM:Checkbox("Use Overloads", "activateOverloads", true)
SM:Checkbox("Use Invoke Death (<20.5% HP)", "useInvokeDeath", false)

-- Healing/Utility Tab
SM:AddTab("Healing & Utility")
SM:Checkbox("Use Food (Below 70% HP)", "useFood", true)
SM:Checkbox("Use Excalibur (Below 90% HP)", "useExcalibur", false)
SM:Checkbox("Use Elven Ritual Shard", "useElvenRitualShard", false)

-- Prayers Tab - Standard
SM:AddTab("Prayers (Standard)")
SM:Checkbox("Eagle Eye (Range T2)", "activateEagleEye", false)
SM:Checkbox("Rigour (Range T4)", "activateRigour", false)
SM:Checkbox("Overpowering Force (Range T5)", "activateOverpoweringForce", false)
SM:Checkbox("Mystic Might (Magic T2)", "activateMysticMight", false)
SM:Checkbox("Augury (Magic T4)", "activateAugury", false)
SM:Checkbox("Overcharge (Magic T5)", "activateOvercharge", false)
SM:Checkbox("Chivalry (Melee T3)", "activateChivalry", false)
SM:Checkbox("Piety (Melee T4)", "activatePiety", false)

-- Curses Tab
SM:AddTab("Curses")
SM:Checkbox("Soul Split", "activateSoulSplit", false)
SM:Checkbox("Anguish (Range T2)", "activateAnguish", false)
SM:Checkbox("Torment (Magic T2)", "activateTorment", false)
SM:Checkbox("Turmoil (Melee T2)", "activateTurmoil", false)
SM:Checkbox("Malevolence (Melee T5)", "activateMalevolence", false)
SM:Checkbox("Desolation (Range T5)", "activateDesolation", false)
SM:Checkbox("Affliction (Magic T5)", "activateAffliction", false)

-- Necromancy Tab
SM:AddTab("Necromancy")
SM:Checkbox("Sanctity", "activateSanctity", false)
SM:Checkbox("Hand of Doom", "activateHandOfDoom", false)
SM:Checkbox("Accelerated Decay", "activateAcceleratedDecay", false)
SM:Checkbox("Sorrow", "activateSorrow", false)
SM:Checkbox("Ruination", "activateRuination", false)