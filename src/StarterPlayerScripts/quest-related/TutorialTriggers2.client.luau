-- SPDX-License-Identifier: MIT
--
-- Shows the weapon selection hint and then the tutorial end hint when the player
-- touches the tutorial triggers.

task.spawn(function()
	local triggers = workspace:WaitForChild("triggers", 10)
	if not triggers then
		return
	end

	local weapon1 = triggers:WaitForChild("weaponSelectionTrigger", 10)
	local weapon2 = triggers:WaitForChild("weaponSelectionTrigger2", 10)
	local wpntext = triggers:WaitForChild("weaponSelect", 10)
	local tutorialtext = triggers:WaitForChild("tutorialFin", 10)

	if not (weapon1 and weapon2 and wpntext and tutorialtext) then
		return
	end

	local weapontriggered = false

	weapon1.Touched:Connect(function()
		if not weapontriggered then
			weapontriggered = true
			local gui = wpntext:FindFirstChild("BillboardGui")
			if gui then
				gui.Enabled = true
			end
		end
	end)

	weapon2.Touched:Connect(function()
		local gui1 = wpntext:FindFirstChild("BillboardGui")
		if gui1 then
			gui1.Enabled = false
		end
		local gui2 = tutorialtext:FindFirstChild("BillboardGui")
		if gui2 then
			gui2.Enabled = true
		end
	end)
end)
