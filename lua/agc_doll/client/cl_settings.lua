local syncVersion = 0
local syncingControls = false
local settingControls = {}

local function requestSettings()
    net.Start("AGCDoll.SyncSettings")
    net.SendToServer()
end

local function setSetting(name, value)
    net.Start("AGCDoll.SetSetting")
    net.WriteString(name)
    net.WriteString(tostring(value))
    net.SendToServer()
end

net.Receive("AGCDoll.SyncSettings", function()
    syncVersion = syncVersion + 1
    syncingControls = true
    local count = net.ReadUInt(6)

    for _ = 1, count do
        local name = net.ReadString()
        local value = net.ReadString()
        local control = settingControls[name]
        if IsValid(control) then
            if control.SetChecked then
                control:SetChecked(tostring(value) == "1")
            elseif control.SetValue then
                local number = tonumber(value)
                if number then
                    control:SetValue(number)
                end
            end
        end
    end

    syncingControls = false
end)

local function addDescription(panel, text)
    local label = panel:Help(text)
    if IsValid(label) then
        label:SetDark(true)
    end
end

local function addCheckbox(panel, name, label, description)
    local checkbox = panel:CheckBox(label)
    settingControls[name] = checkbox
    checkbox.OnChange = function(_, checked)
        if syncVersion > 0 and not syncingControls then
            setSetting(name, checked and "1" or "0")
        end
    end
    addDescription(panel, description)
    return checkbox
end

local function addSlider(panel, name, label, description, minimum, maximum, decimals)
    local slider = panel:NumSlider(label, nil, minimum, maximum, decimals)
    settingControls[name] = slider
    slider.OnValueChanged = function(_, value)
        if syncVersion > 0 and not syncingControls then
            setSetting(name, math.Round(value, decimals))
        end
    end
    addDescription(panel, description)
    return slider
end

hook.Add("PopulateToolMenu", "AGCDoll.SettingsMenu", function()
    spawnmenu.AddToolMenuOption("Utilities", "AGC Doll", "AGCDollSettings", "AGC Doll", "", "", function(panel)
        panel:ClearControls()
        panel:AddControl("Header", {
            Description = "Procedural ragdoll impacts, NPC reactions and impact sounds."
        })
        panel:Help("Настройки применяются в окне спавнмена. На сервере для изменения нужен статус администратора.")

        panel:AddControl("Label", { Text = "Основное" })
        addCheckbox(panel, "agc_doll_active_body", "Активное тело и физика после смерти", "Единый переключатель: процедурное падение с инерцией, активное тело и спотыкание NPC с реакцией на рану.")
        addCheckbox(panel, "agc_doll_post_death_twitch", "Тряска рекдола после смерти", "Рекдолл NPC дёргается и покачивается несколько секунд перед переходом к обычной физике.")
        addCheckbox(panel, "agc_doll_npc_reactions", "Реакции живых NPC", "Болевые звуки и ограничение частоты реакций на несмертельный урон.")
        addCheckbox(panel, "agc_doll_sounds", "Звуки столкновений", "Мягкие и сильные звуки ragdoll с учётом поверхности и массы части.")
        addCheckbox(panel, "agc_doll_npc_limb_disable_wound_reach", "Отключить тягу руки к ране при попадании в конечность", "При попадании в ногу или руку NPC не будет тянуть руку к месту ранения.")
        addCheckbox(panel, "agc_doll_debug_hit_zones", "Отладка зон попадания", "Выводит определённую зону попадания в серверную консоль.")

        panel:AddControl("Label", { Text = "Сила падения" })
        addSlider(panel, "agc_doll_force_scale", "Сила основного импульса", "Множитель силы импульса у ближайшей к попаданию части.", 0, 2, 2)
        addSlider(panel, "agc_doll_max_impulse", "Лимит основного импульса", "Максимальная сила, передаваемая поражённой части.", 0, 50000, 0)
        addSlider(panel, "agc_doll_core_impulse_scale", "Реакция корпуса", "Дополнительная доля импульса, передаваемая позвоночнику или корпусу.", 0, 1, 2)
        addSlider(panel, "agc_doll_max_core_impulse", "Лимит корпуса", "Максимальная сила дополнительной реакции корпуса.", 0, 10000, 0)
        addSlider(panel, "agc_doll_momentum_scale", "Сохранение движения", "Насколько сильно скорость цели переносится в ragdoll.", 0, 10, 2)
        addSlider(panel, "agc_doll_max_momentum_impulse", "Лимит движения", "Максимальный импульс сохранённой инерции.", 0, 10000, 0)

        panel:AddControl("Label", { Text = "NPC" })
        addSlider(panel, "agc_doll_npc_stumble_balance_duration", "Длительность спотыкания", "Базовое время процедурной потери равновесия после смерти.", 0.1, 5, 2)
        addSlider(panel, "agc_doll_npc_limb_stumble_duration_scale", "Множитель времени при попадании в конечность", "Как дольше NPC будет качаться после попадания в ногу или руку.", 0.1, 20, 2)
        addSlider(panel, "agc_doll_npc_limb_leg_buckling_scale", "Сила подгиба ноги при попадании в ногу", "Коэффициент крутящего момента в ногу при попадании в ногу.", 0, 5, 2)
        addSlider(panel, "agc_doll_npc_reaction_min_damage", "Минимальный урон реакции", "Урон меньше этого порога живой NPC проигнорирует.", 0, 1000, 0)
        addSlider(panel, "agc_doll_npc_reaction_cooldown", "Пауза реакций NPC", "Минимальный интервал между болевыми реакциями одного NPC.", 0.5, 5, 2)

        panel:AddControl("Label", { Text = "Тряска после смерти" })
        addSlider(panel, "agc_doll_post_death_twitch_duration", "Длительность тряски", "Сколько секунд рекдолл будет дёргаться после смерти.", 0.5, 10, 2)
        addSlider(panel, "agc_doll_post_death_twitch_interval", "Интервал дёргания", "Как часто применяются импульсы к конечностям.", 0.05, 1, 2)
        addSlider(panel, "agc_doll_post_death_twitch_impulse_scale", "Сила дёргания", "Множитель импульса к рукам и ногам.", 0, 3, 2)
        addSlider(panel, "agc_doll_post_death_twitch_max_impulse", "Лимит дёргания", "Максимальный импульс, передаваемый одной конечности.", 0, 10000, 0)
        addSlider(panel, "agc_doll_post_death_twitch_torque_scale", "Крутящий момент", "Сила поворота отдельных частей тела.", 0, 50, 0)
        addSlider(panel, "agc_doll_post_death_twitch_damage_scale", "Множитель урона в тряску", "Часть урона от убивающего удара превращается в силу тряски (0–0.5).", 0, 0.5, 2)
        addSlider(panel, "agc_doll_post_death_twitch_damage_max", "Максимум урона в тряску", "Верхний предел урона, который может быть учтён в тряске (1–50).", 1, 50, 0)
        addSlider(panel, "agc_doll_post_death_twitch_limb_boost", "Буст тряски конечностей", "Множитель силы дёргания для рук и ног (1–5×).", 1, 5, 2)

        panel:AddControl("Label", { Text = "Звуки" })
        addSlider(panel, "agc_doll_sound_min_speed", "Порог звука", "Минимальная относительная скорость столкновения.", 20, 1000, 0)
        addSlider(panel, "agc_doll_sound_hard_speed", "Порог сильного звука", "Скорость, начиная с которой выбирается hard-звук.", 100, 2000, 0)
        addSlider(panel, "agc_doll_sound_max_volume_speed", "Максимальная громкость", "Скорость, на которой громкость достигает максимума.", 200, 5000, 0)
        addSlider(panel, "agc_doll_sound_cooldown", "Пауза звуков", "Минимальный интервал между звуками одного ragdoll.", 0.1, 3, 2)

        panel:ControlHelp("Рекомендуемый сброс полезен, если настройки стали агрессивными или нестабильными.")
        local reset = panel:AddControl("Button", {
            Text = "Сбросить AGC Doll к стандартным",
            Command = ""
        })
        reset.DoClick = function()
            net.Start("AGCDoll.ResetSettings")
            net.SendToServer()
        end

        requestSettings()
    end)
end)
