# Pet skins: one smooth body per look

The store models are piles of separate parts, which shows at the joints. So the body (torso, neck, legs, tail) of each pet is our own sculpted
mesh, with bones and blended colours. The head, ears, paws, fur tufts and ice of the model stay separate parts.

- `PetSkinBaker.luau`: melts balls and limbs into one surface, gives it bones and colours, lays flat patterns on it.
- `PetSkinForms.luau`: the body of each species (sizes on the model's joints), its colouring and its pattern.
- In the place: `ReplicatedStorage.PetModels.<Species>.Skin1..5`, `GoldenSkin…`, `…Glow` (patterns that shine). Attributes: `Skin` ("Look" or
  "Golden"), `From`/`To` (rarities), `Glows`. `PetRigs` moves their bones. The tail's bones are `P1`, `P2`, ...

**The colours are baked in.** After changing a body or tail colour, or a pattern, in `PetLookConfig`, make that skin again:

1. Put the two files for a moment in `src/game/client` (Rojo syncs them), require copies of them in Edit mode with a copy of `PetLookConfig`.
2. `Forms.Sculpt(species, model, withTail)` → `Forms.Pattern(species, form, rarity)` → `Baker.Mesh(form, true, patches, Forms.Paint(species, model, coat, look.Tails.Colors), coat)`.
3. `AssetService:CreatePlatformContentAsync(mesh, Enum.AssetType.Mesh, { Name = … })` stores it in the owner's account; make the part from the
   returned content (`CreateMeshPartAsync`), at `CFrame.new(mesh:GetCenter())`, white, Plaster. A mesh that isn't stored is gone in play.
4. Take the two files out of `src` again.

Only store meshes that we made ourselves. Roblox doesn't let us load the geometry of the store models, so don't copy it.
Check materials in play, not in Edit: Sandstone and Concrete show stains there. Plaster is clean.
