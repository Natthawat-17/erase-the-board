local out = {}
for _, s in game:GetService("SoundService").SfxProbe2:GetChildren() do
  table.insert(out, s.Name .. "," .. tostring(s.IsLoaded) .. "," .. string.format("%.3f", s.TimeLength))
end
return table.concat(out, "\n")
