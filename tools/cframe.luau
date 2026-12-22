-- Lune의 CFrame.lookAt은 일부 방향(-Z 등)에서 Roblox와 다른 결과를 내므로 같은 규칙으로 직접 계산한다.
return function(roblox)
	local V, C = roblox.Vector3, roblox.CFrame
	local fixed = {}
	for k, v in C do fixed[k] = v end
	function fixed.lookAt(at, to)
		local back = (at - to).Unit
		local right = V.new(0, 1, 0):Cross(back)
		right = right.Magnitude < 1e-4 and V.new(1, 0, 0) or right.Unit
		local up = back:Cross(right)
		return C.new(at.X, at.Y, at.Z, right.X, up.X, back.X, right.Y, up.Y, back.Y, right.Z, up.Z, back.Z)
	end
	return fixed
end
