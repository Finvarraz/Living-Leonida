--!strict
-- Living Leonida: who's in the crew.
--
-- Each member's model, name, bio, face picture and outfits. The first outfit is
-- what they wear anyway. To add someone: give them an outfit list and an entry in
-- CREW (and a place to live in leonida_places).

local L = require("leonida_core")

type Member = L.Member
type Outfit = L.Outfit

-- Raul's outfits. The game lists 45 for cs_raul (its model outfit table: the map
-- at 0x1478A9640 keyed by joaat of the model name, found from
-- MISC::_REQUEST_OUTFIT_FROM_MODEL; outfit_probe.luau.disabled reads it). It keeps
-- only hashes; these are the distinct, clean ones, named from screenshots (the rest
-- repeat them with or without glasses, or are mission states: dirty, bloodied).
-- Pictures were cropped from in-game screenshots.
local RAUL_OUTFITS: { Outfit } = {
    { hash = 0x31979DC0, name = "Linen Shirt", pic = "crew_assets/outfits/raul_01.jpg" },
    { hash = 0x37FAF206, name = "Leather Jacket & Scarf", pic = "crew_assets/outfits/raul_02.jpg" },
    { hash = 0xD01C8E41, name = "Leather Jacket", pic = "crew_assets/outfits/raul_09.jpg" },
    { hash = 0x6A448F6A, name = "Plum Shirt", pic = "crew_assets/outfits/raul_04.jpg" },
    { hash = 0x8BD55F99, name = "Charcoal Shirt", pic = "crew_assets/outfits/raul_15.jpg" },
    { hash = 0x1496FEE4, name = "Brown Knit Shirt", pic = "crew_assets/outfits/raul_17.jpg" },
    { hash = 0xA89A206C, name = "Mint Shirt", pic = "crew_assets/outfits/raul_16.jpg" },
    { hash = 0x5C366E8A, name = "Olive Shirt", pic = "crew_assets/outfits/raul_23.jpg" },
    { hash = 0xB17B08A9, name = "Denim Shirt", pic = "crew_assets/outfits/raul_42.jpg" },
    { hash = 0xE74C097B, name = "Palm Print & Cap", pic = "crew_assets/outfits/raul_12.jpg" },
    { hash = 0xD0E42614, name = "Black Tee", pic = "crew_assets/outfits/raul_06.jpg" },
    { hash = 0x68B6B759, name = "White Tee", pic = "crew_assets/outfits/raul_07.jpg" },
    { hash = 0x94CFE480, name = "Cream Suit", pic = "crew_assets/outfits/raul_05.jpg" },
    { hash = 0x8C7CCD5A, name = "Cream Suit, Black Shirt", pic = "crew_assets/outfits/raul_27.jpg" },
    { hash = 0x8D1537B7, name = "Grey Blazer", pic = "crew_assets/outfits/raul_25.jpg" },
    { hash = 0x1FD3E559, name = "Polo & Apron", pic = "crew_assets/outfits/raul_20.jpg" },
    { hash = 0x27D7439E, name = "Hi-Vis Vest", pic = "crew_assets/outfits/raul_22.jpg" },
    { hash = 0x0E1841E2, name = "Hi-Vis, Masked", pic = "crew_assets/outfits/raul_21.jpg" },
    { hash = 0x2DF996D5, name = "Body Armor", pic = "crew_assets/outfits/raul_10.jpg" },
    { hash = 0xA388764E, name = "Body Armor, Skull Mask", pic = "crew_assets/outfits/raul_37.jpg" },
    { hash = 0x33C4226A, name = "Cream Suit, Skull Mask", pic = "crew_assets/outfits/raul_11.jpg" },
}

-- Brian's outfits. The game lists 20 for cs_brian_heder; these are the distinct
-- ones, named from in-game screenshots (the rest repeat them with other glasses).
-- The first is what he wears anyway.
local BRIAN_OUTFITS: { Outfit } = {
    { hash = 0x31979DC0, name = "Fish Print Shirt", pic = "crew_assets/outfits/brian_01.jpg" },
    { hash = 0xD1465E14, name = "Palm Print Shirt", pic = "crew_assets/outfits/brian_03.jpg" },
    { hash = 0x69CFE2C7, name = "Navy Palm Shirt", pic = "crew_assets/outfits/brian_10.jpg" },
    { hash = 0x51E9128A, name = "Red Leaf Shirt", pic = "crew_assets/outfits/brian_12.jpg" },
    { hash = 0x37172290, name = "Light Blue Shirt", pic = "crew_assets/outfits/brian_15.jpg" },
    { hash = 0x6A91A1AC, name = "Navy Shirt", pic = "crew_assets/outfits/brian_14.jpg" },
    { hash = 0x8DF66F6A, name = "Khaki Shirt", pic = "crew_assets/outfits/brian_04.jpg" },
    { hash = 0x5507DE71, name = "White Tank Top", pic = "crew_assets/outfits/brian_17.jpg" },
    { hash = 0x63EBB769, name = "Bandana & Tank", pic = "crew_assets/outfits/brian_06.jpg" },
    { hash = 0x7257E0F5, name = "Cap & Tank", pic = "crew_assets/outfits/brian_11.jpg" },
    { hash = 0x67D73E66, name = "Swim Trunks", pic = "crew_assets/outfits/brian_13.jpg" },
}

-- Andrea's outfits. The game lists 35 for cs_andrea; these are the distinct,
-- clean ones, named from in-game screenshots (the rest repeat them with other
-- hair or glasses, or are mission states). The first is what she wears anyway.
local ANDREA_OUTFITS: { Outfit } = {
    { hash = 0x31979DC0, name = "Green Bomber", pic = "crew_assets/outfits/andrea_01.jpg" },
    { hash = 0xF02A0836, name = "Leather Jacket", pic = "crew_assets/outfits/andrea_02.jpg" },
    { hash = 0xCED00127, name = "Plaid Overshirt", pic = "crew_assets/outfits/andrea_08.jpg" },
    { hash = 0xBCC6904F, name = "Crop Top & Flannel", pic = "crew_assets/outfits/andrea_32.jpg" },
    { hash = 0x6A448F6A, name = "White Crop Tee", pic = "crew_assets/outfits/andrea_04.jpg" },
    { hash = 0xF82D26C9, name = "Striped Tank", pic = "crew_assets/outfits/andrea_13.jpg" },
    { hash = 0xDF1F7557, name = "Black Sweater & Shorts", pic = "crew_assets/outfits/andrea_14.jpg" },
    { hash = 0x8D1537B7, name = "Snakeskin Halter", pic = "crew_assets/outfits/andrea_21.jpg" },
    { hash = 0x9FA68323, name = "Hoodie & Cap", pic = "crew_assets/outfits/andrea_20.jpg" },
    { hash = 0x8BD55F99, name = "Beige Blazer", pic = "crew_assets/outfits/andrea_11.jpg" },
    { hash = 0x03538305, name = "Black Blazer", pic = "crew_assets/outfits/andrea_12.jpg" },
    { hash = 0x85FE46DD, name = "Cream Suit", pic = "crew_assets/outfits/andrea_05.jpg" },
    { hash = 0xD01C8E41, name = "Red Jumpsuit", pic = "crew_assets/outfits/andrea_07.jpg" },
    { hash = 0xC341AC36, name = "White Polo", pic = "crew_assets/outfits/andrea_19.jpg" },
    { hash = 0x1FD3E559, name = "Polo & Apron", pic = "crew_assets/outfits/andrea_17.jpg" },
    { hash = 0x0E1841E2, name = "Hi-Vis Vest", pic = "crew_assets/outfits/andrea_18.jpg" },
    { hash = 0x5BCA7276, name = "Body Armor", pic = "crew_assets/outfits/andrea_29.jpg" },
    { hash = 0x2DF996D5, name = "Body Armor, Skull Mask", pic = "crew_assets/outfits/andrea_28.jpg" },
    { hash = 0x33C4226A, name = "Cream Suit, Skull Mask", pic = "crew_assets/outfits/andrea_25.jpg" },
    { hash = 0x4C2C865F, name = "Red Jumpsuit, Ski Mask", pic = "crew_assets/outfits/andrea_22.jpg" },
    { hash = 0x5A6622D2, name = "Red Jumpsuit, Armor", pic = "crew_assets/outfits/andrea_23.jpg" },
}

-- Dre'Quan's own outfits, in the game's order. Left out: 0x95CEA1D2 (the denim
-- jacket with a bleeding head wound), 0x6C5FBCE7 (same as the red tee) and
-- 0x0F0352E2 (same as the green shirt with the white cap).
local DREQUAN_OUTFITS: { Outfit } = {
    { hash = 0x31979DC0, name = "Grey Sweatshirt, Black Cap", pic = "crew_assets/outfits/drequan_01.jpg" },
    { hash = 0xF8D83757, name = "Camo Overshirt, Purple Cap", pic = "crew_assets/outfits/drequan_02.jpg" },
    { hash = 0xCFF26689, name = "Green Varsity Jacket", pic = "crew_assets/outfits/drequan_03.jpg" },
    { hash = 0x7F94152F, name = "Manatees Jersey", pic = "crew_assets/outfits/drequan_04.jpg" },
    { hash = 0xEE9B140B, name = "Paisley Shirt, Bucket Hat", pic = "crew_assets/outfits/drequan_05.jpg" },
    { hash = 0x10854D33, name = "Grey Sweatshirt, Red Cap", pic = "crew_assets/outfits/drequan_06.jpg" },
    { hash = 0xDA0C176F, name = "Red Tee", pic = "crew_assets/outfits/drequan_07.jpg" },
    { hash = 0x94CD6254, name = "Camo Hoodie", pic = "crew_assets/outfits/drequan_08.jpg" },
    { hash = 0x25FB04B1, name = "Black Shirt", pic = "crew_assets/outfits/drequan_09.jpg" },
    { hash = 0x405F3979, name = "Cream Print Shirt", pic = "crew_assets/outfits/drequan_10.jpg" },
    { hash = 0x5CB4198E, name = "Yellow Vest", pic = "crew_assets/outfits/drequan_11.jpg" },
    { hash = 0xD6DB8DE3, name = "Yellow Vest, Worn", pic = "crew_assets/outfits/drequan_12.jpg" },
    { hash = 0x41C33861, name = "Green Shirt, White Cap", pic = "crew_assets/outfits/drequan_13.jpg" },
    { hash = 0x9153D785, name = "Life Vest", pic = "crew_assets/outfits/drequan_14.jpg" },
    { hash = 0x5DC032C0, name = "White Tank Top", pic = "crew_assets/outfits/drequan_15.jpg" },
    { hash = 0xEAA74B86, name = "Denim Jacket", pic = "crew_assets/outfits/drequan_16.jpg" },
    { hash = 0x0360FCA5, name = "Beige Sweater, White Cap", pic = "crew_assets/outfits/drequan_18.jpg" },
    { hash = 0xF8285EDB, name = "Sessanta Nove Tee, Beanie", pic = "crew_assets/outfits/drequan_20.jpg" },
    { hash = 0xCC7D6915, name = "Red Tee, Bucket Hat", pic = "crew_assets/outfits/drequan_22.jpg" },
    { hash = 0x37172290, name = "Check Shirt, Beanie", pic = "crew_assets/outfits/drequan_23.jpg" },
    { hash = 0xB387068B, name = "Strapz Tee", pic = "crew_assets/outfits/drequan_24.jpg" },
    { hash = 0x8C7CCD5A, name = "Eris Tee", pic = "crew_assets/outfits/drequan_25.jpg" },
    { hash = 0xA13761EC, name = "Grey Hoodie", pic = "crew_assets/outfits/drequan_26.jpg" },
    { hash = 0x42DDCBA6, name = "Olive Shirt", pic = "crew_assets/outfits/drequan_27.jpg" },
    { hash = 0x87660501, name = "Sessanta Nove Tee", pic = "crew_assets/outfits/drequan_28.jpg" },
    { hash = 0x98114FA0, name = "Hoodie, Ski Mask", pic = "crew_assets/outfits/drequan_29.jpg" },
    { hash = 0x836FC70B, name = "Print Shirt, Bucket Hat", pic = "crew_assets/outfits/drequan_30.jpg" },
    { hash = 0xFF08A216, name = "Plaid Shirt, Red Cap", pic = "crew_assets/outfits/drequan_31.jpg" },
    { hash = 0x85BAAAF3, name = "Varsity Jacket, Print Tee", pic = "crew_assets/outfits/drequan_32.jpg" },
    { hash = 0xBD717782, name = "Scacha Shirt", pic = "crew_assets/outfits/drequan_33.jpg" },
    { hash = 0x71EC1147, name = "Football Uniform", pic = "crew_assets/outfits/drequan_34.jpg" },
    { hash = 0x7917BA1E, name = "Check Shirt, Bucket Hat", pic = "crew_assets/outfits/drequan_35.jpg" },
    { hash = 0x8BD55F99, name = "Mint Shirt, Camo Pants", pic = "crew_assets/outfits/drequan_36.jpg" },
}

-- Karim's own outfits, in the game's order (previews shot in his room upstairs,
-- brightened). Left out: 0x94CFE480 (its shot caught the wrong room).
local KARIM_OUTFITS: { Outfit } = {
    { hash = 0x31979DC0, name = "Guffy Hoodie, White Shades", pic = "crew_assets/outfits/karim_01.jpg" },
    { hash = 0xD0E42614, name = "Zip Hoodie, Chain", pic = "crew_assets/outfits/karim_02.jpg" },
    { hash = 0x7257E0F5, name = "Black Vest, Print Tee", pic = "crew_assets/outfits/karim_03.jpg" },
    { hash = 0xCED00127, name = "Zip Hoodie, White Joggers", pic = "crew_assets/outfits/karim_04.jpg" },
    { hash = 0x68B6B759, name = "Zip Hoodie, Tan Trousers", pic = "crew_assets/outfits/karim_05.jpg" },
    { hash = 0x6A448F6A, name = "Zip Hoodie, Blue Print Tee", pic = "crew_assets/outfits/karim_06.jpg" },
    { hash = 0x73003EB3, name = "Hood Up, Graphic Tee", pic = "crew_assets/outfits/karim_07.jpg" },
    { hash = 0xF82D26C9, name = "Guffy Hoodie, Jeans", pic = "crew_assets/outfits/karim_08.jpg" },
    { hash = 0xA89A206C, name = "Hood Up, White Joggers", pic = "crew_assets/outfits/karim_09.jpg" },
    { hash = 0x0C44BE3B, name = "Grey Zip Hoodie", pic = "crew_assets/outfits/karim_10.jpg" },
    { hash = 0x1FD3E559, name = "Grey Hoodie, Hood Up", pic = "crew_assets/outfits/karim_11.jpg" },
    { hash = 0x85FE46DD, name = "Track Jacket, Plaid Shorts", pic = "crew_assets/outfits/karim_12.jpg" },
    { hash = 0xD01C8E41, name = "Zip Hoodie, Cap", pic = "crew_assets/outfits/karim_13.jpg" },
    { hash = 0xE69E4BE6, name = "Guffy Hoodie, White Joggers", pic = "crew_assets/outfits/karim_14.jpg" },
    { hash = 0x16770DA5, name = "Zip Hoodie, Jeans", pic = "crew_assets/outfits/karim_15.jpg" },
    { hash = 0xFDB84DD5, name = "Hood Up, Cap", pic = "crew_assets/outfits/karim_17.jpg" },
    { hash = 0xEAC527EF, name = "Hood Up, Worn", pic = "crew_assets/outfits/karim_18.jpg" },
    { hash = 0xDF1F7557, name = "Guffy Hoodie, Sunglasses", pic = "crew_assets/outfits/karim_19.jpg" },
}

-- Felipe's own outfits, in the game's order. Left out: 0x85FE46DD (same as the
-- tactical vest).
local FELIPE_OUTFITS: { Outfit } = {
    { hash = 0xF20B421B, name = "White Tank, Gold Chain", pic = "crew_assets/outfits/felipe_01.jpg" },
    { hash = 0xD0E42614, name = "Dirty Tank, Safety Glasses", pic = "crew_assets/outfits/felipe_02.jpg" },
    { hash = 0x7257E0F5, name = "Black Tank, Coveralls", pic = "crew_assets/outfits/felipe_03.jpg" },
    { hash = 0x6A448F6A, name = "White Long Sleeve", pic = "crew_assets/outfits/felipe_04.jpg" },
    { hash = 0x94CFE480, name = "Tactical Vest", pic = "crew_assets/outfits/felipe_05.jpg" },
    { hash = 0x8D3C3CE5, name = "Grey Tank, Beanie", pic = "crew_assets/outfits/felipe_07.jpg" },
    { hash = 0xE69E4BE6, name = "Red Tee, Worn", pic = "crew_assets/outfits/felipe_08.jpg" },
    { hash = 0x31979DC0, name = "White Tank", pic = "crew_assets/outfits/felipe_09.jpg" },
    { hash = 0x04252B43, name = "Denim Coveralls, Beanie", pic = "crew_assets/outfits/felipe_10.jpg" },
    { hash = 0x24881A84, name = "Dirty Tank, Work Gloves", pic = "crew_assets/outfits/felipe_11.jpg" },
}

-- Nicole's own outfits, in the game's order. Left out: 0xDC7E739B (same as the
-- black tank with jeans), 0xF958AD94 and 0xE74C097B (bloodied, from a mission).
local NICOLE_OUTFITS: { Outfit } = {
    { hash = 0x31979DC0, name = "Black Tank, Jeans", pic = "crew_assets/outfits/nicole_01.jpg" },
    { hash = 0x3F4D392B, name = "Black Cami, White Trousers", pic = "crew_assets/outfits/nicole_02.jpg" },
    { hash = 0x6A448F6A, name = "Black Tank, Green Trousers", pic = "crew_assets/outfits/nicole_04.jpg" },
    { hash = 0x94CFE480, name = "Burgundy Blazer", pic = "crew_assets/outfits/nicole_05.jpg" },
    { hash = 0xCED00127, name = "Pink Sweater", pic = "crew_assets/outfits/nicole_06.jpg" },
    { hash = 0x8D3C3CE5, name = "Blue Graphic Cami", pic = "crew_assets/outfits/nicole_07.jpg" },
    { hash = 0x85FE46DD, name = "Burgundy Blazer, Neck Gaiter", pic = "crew_assets/outfits/nicole_08.jpg" },
    { hash = 0x33C4226A, name = "Burgundy Blazer, Skull Mask", pic = "crew_assets/outfits/nicole_09.jpg" },
    { hash = 0x2DF996D5, name = "Body Armor", pic = "crew_assets/outfits/nicole_10.jpg" },
    { hash = 0x5BCA7276, name = "Body Armor, Skull Mask", pic = "crew_assets/outfits/nicole_11.jpg" },
    { hash = 0xE69E4BE6, name = "Striped Shirt, Glasses", pic = "crew_assets/outfits/nicole_13.jpg" },
    { hash = 0xD4CBA841, name = "Striped Shirt", pic = "crew_assets/outfits/nicole_15.jpg" },
}

-- Pilot Pete's own outfits, in the game's order. Left out: 0xD926AE95 (same as
-- the striped tee).
local PETE_OUTFITS: { Outfit } = {
    { hash = 0x7257E0F5, name = "Field Jacket, Striped Tee", pic = "crew_assets/outfits/pete_01.jpg" },
    { hash = 0xE6DF9CBB, name = "Field Jacket, Flight Headset", pic = "crew_assets/outfits/pete_02.jpg" },
    { hash = 0x31979DC0, name = "Field Jacket, Red Tee", pic = "crew_assets/outfits/pete_04.jpg" },
}

-- Vicki's own outfits, in the game's order. Left out: 0x85D0DBB0 and 0x738AB724
-- (topless dancer outfits).
local VICKI_OUTFITS: { Outfit } = {
    { hash = 0xC9754ACF, name = "Crop Top, Black Shorts", pic = "crew_assets/outfits/vicki_01.jpg" },
    { hash = 0x31979DC0, name = "Crop Top, Pink Camo Shorts", pic = "crew_assets/outfits/vicki_02.jpg" },
    { hash = 0x79468438, name = "Black Tank, Denim Shorts", pic = "crew_assets/outfits/vicki_03.jpg" },
    { hash = 0x8E1D8774, name = "Delights Tank, Ripped Jeans", pic = "crew_assets/outfits/vicki_04.jpg" },
    { hash = 0xFFDF7376, name = "Halter Top, Flannel", pic = "crew_assets/outfits/vicki_05.jpg" },
    { hash = 0xB714260D, name = "Crop Top, Sunglasses", pic = "crew_assets/outfits/vicki_06.jpg" },
    { hash = 0xB30DD3B8, name = "Delights Cabaret Tank", pic = "crew_assets/outfits/vicki_07.jpg" },
    { hash = 0x7D0F2F8B, name = "Striped Dress", pic = "crew_assets/outfits/vicki_08.jpg" },
    { hash = 0x3AA513A1, name = "Gingham Top, Bandana", pic = "crew_assets/outfits/vicki_09.jpg" },
    { hash = 0xEE0086AE, name = "Black Tank, Long Hair", pic = "crew_assets/outfits/vicki_10.jpg" },
    { hash = 0xC4B276E5, name = "Pink Tank, Bandana", pic = "crew_assets/outfits/vicki_11.jpg" },
    { hash = 0x565770A3, name = "Black Bikini", pic = "crew_assets/outfits/vicki_12.jpg" },
    { hash = 0x97FD0004, name = "Fishnet Stage Outfit", pic = "crew_assets/outfits/vicki_13.jpg" },
}

-- Cal's own outfits, in the game's order. Left out: 0x3B742860, 0xEE05907A,
-- 0xDBCA9A97, 0x868F0281, 0xB10281DE and 0x1A23119C (same as another, at most
-- the shoes differ), 0x4D781BC0 (its shot caught the wrong place) and
-- 0xEED9C6E8 (grimy and bruised, from a mission).
local CAL_OUTFITS: { Outfit } = {
    { hash = 0x6CFA5CA3, name = "Pink Tee, Bucket Hat", pic = "crew_assets/outfits/cal_01.jpg" },
    { hash = 0x20E55B83, name = "Shirtless, Jean Shorts", pic = "crew_assets/outfits/cal_02.jpg" },
    { hash = 0x6DE7CD0B, name = "Video Games Tee, Print Cap", pic = "crew_assets/outfits/cal_03.jpg" },
    { hash = 0x3DB09683, name = "Palm Shirt, Green Tee", pic = "crew_assets/outfits/cal_04.jpg" },
    { hash = 0xD0527DE5, name = "Briefs, Glasses", pic = "crew_assets/outfits/cal_05.jpg" },
    { hash = 0xDD8F9185, name = "Leaf Shirt, Bucket Hat", pic = "crew_assets/outfits/cal_06.jpg" },
    { hash = 0x0F584DD6, name = "Floral Shirt, Tinted Glasses", pic = "crew_assets/outfits/cal_07.jpg" },
    { hash = 0xF1A71274, name = "Floral Shirt, Cap Forward", pic = "crew_assets/outfits/cal_08.jpg" },
    { hash = 0x32E2FF7E, name = "Geo Shirt, Cap", pic = "crew_assets/outfits/cal_09.jpg" },
    { hash = 0x9FF80BDA, name = "Shirtless, Print Cap", pic = "crew_assets/outfits/cal_10.jpg" },
    { hash = 0x01E836B3, name = "Open Floral Shirt, Bucket Hat", pic = "crew_assets/outfits/cal_11.jpg" },
    { hash = 0xEF7591CE, name = "Shirtless, Bucket Hat", pic = "crew_assets/outfits/cal_12.jpg" },
    { hash = 0x7F94152F, name = "Leaf Shirt, Pink Tee", pic = "crew_assets/outfits/cal_13.jpg" },
    { hash = 0x5DBB021C, name = "Shirtless, Sweatpants", pic = "crew_assets/outfits/cal_14.jpg" },
    { hash = 0x51E9128A, name = "Green Tee, Print Cap", pic = "crew_assets/outfits/cal_17.jpg" },
    { hash = 0x67D73E66, name = "Swim Trunks, Bucket Hat", pic = "crew_assets/outfits/cal_18.jpg" },
    { hash = 0x5B36373C, name = "Leaf Shirt", pic = "crew_assets/outfits/cal_19.jpg" },
    { hash = 0x6A91A1AC, name = "Brian's Boats Tee, Print Cap", pic = "crew_assets/outfits/cal_20.jpg" },
    { hash = 0x7EE5910B, name = "Palm Shirt", pic = "crew_assets/outfits/cal_21.jpg" },
    { hash = 0x3BCB0AD3, name = "Palm Shirt, Red Beanie", pic = "crew_assets/outfits/cal_22.jpg" },
    { hash = 0xB8CE0993, name = "Open Floral Shirt, Shades", pic = "crew_assets/outfits/cal_23.jpg" },
    { hash = 0x37172290, name = "Swim Trunks, Cap", pic = "crew_assets/outfits/cal_24.jpg" },
    { hash = 0x8C7CCD5A, name = "Video Games Tee, Glasses", pic = "crew_assets/outfits/cal_25.jpg" },
    { hash = 0x5507DE71, name = "Pink Tee, Black Shorts", pic = "crew_assets/outfits/cal_26.jpg" },
    { hash = 0x633E7ADE, name = "Geo Shirt", pic = "crew_assets/outfits/cal_27.jpg" },
    { hash = 0x6FA4A434, name = "Brian's Boats Tee, Cap", pic = "crew_assets/outfits/cal_28.jpg" },
    { hash = 0xD284EF92, name = "Field Jacket", pic = "crew_assets/outfits/cal_30.jpg" },
    { hash = 0xFF08E113, name = "Open Floral Shirt, Cap", pic = "crew_assets/outfits/cal_31.jpg" },
    { hash = 0x5DC5A2CD, name = "Interland Tee", pic = "crew_assets/outfits/cal_33.jpg" },
    { hash = 0x5D364DA9, name = "Palm Shirt, Tank Top", pic = "crew_assets/outfits/cal_35.jpg" },
    { hash = 0xA316596C, name = "Tank Top", pic = "crew_assets/outfits/cal_36.jpg" },
    { hash = 0xB0A07480, name = "Briefs", pic = "crew_assets/outfits/cal_37.jpg" },
    { hash = 0x12582396, name = "Floral Shirt, Cap", pic = "crew_assets/outfits/cal_38.jpg" },
    { hash = 0xEEC80DED, name = "Field Jacket, Bucket Hat", pic = "crew_assets/outfits/cal_40.jpg" },
    { hash = 0x61751318, name = "Pink Tee, Cap", pic = "crew_assets/outfits/cal_41.jpg" },
    { hash = 0x35BDFA7E, name = "Pink Tee, Cap, Glasses", pic = "crew_assets/outfits/cal_42.jpg" },
    { hash = 0xA02F62D0, name = "Floral Shirt, Aviators", pic = "crew_assets/outfits/cal_43.jpg" },
}

-- Lori's outfits: 10 of the 13 the game lists for cs_lori_heder. Left out: two
-- mud-covered mission copies (0x3E42EC1C, 0x1E0F2720) and a repeat of the first
-- (0x3F4D392B).
local LORI_OUTFITS: { Outfit } = {
    { hash = 0x31979DC0, name = "Purple Tank, Pink Shorts", pic = "crew_assets/outfits/lori_01.jpg" },
    { hash = 0x20E55B83, name = "Floral Cardigan, Green Shorts", pic = "crew_assets/outfits/lori_02.jpg" },
    { hash = 0x3B742860, name = "Pink Cardigan, Denim Shorts", pic = "crew_assets/outfits/lori_03.jpg" },
    { hash = 0x63EBB769, name = "Print Tee, Cargo Pants", pic = "crew_assets/outfits/lori_04.jpg" },
    { hash = 0x4C9B88C9, name = "Print Tee, Harness, Cap", pic = "crew_assets/outfits/lori_05.jpg" },
    { hash = 0x01E836B3, name = "Tie-Dye Tank, Square Shades", pic = "crew_assets/outfits/lori_07.jpg" },
    { hash = 0xEF7591CE, name = "Tie-Dye Tank, Dark Shades", pic = "crew_assets/outfits/lori_08.jpg" },
    { hash = 0x69CFE2C7, name = "Floral Off-Shoulder Top", pic = "crew_assets/outfits/lori_10.jpg" },
    { hash = 0x51E9128A, name = "Floral Swimsuit", pic = "crew_assets/outfits/lori_11.jpg" },
    { hash = 0x1751A103, name = "Red Off-Shoulder Top", pic = "crew_assets/outfits/lori_13.jpg" },
}

-- Mandy's outfits: all 9 the game lists for cs_mandy.
local MANDY_OUTFITS: { Outfit } = {
    { hash = 0xEFE7506B, name = "White Knot Tank, Denim Shorts", pic = "crew_assets/outfits/mandy_01.jpg" },
    { hash = 0x022CF4F6, name = "Leopard Bikini", pic = "crew_assets/outfits/mandy_02.jpg" },
    { hash = 0x1C412922, name = "White Tank, Rust Shorts", pic = "crew_assets/outfits/mandy_03.jpg" },
    { hash = 0x1560278D, name = "Coral Tee, Biker Shorts", pic = "crew_assets/outfits/mandy_04.jpg" },
    { hash = 0xAB2B81A2, name = "Red Halter, Shades", pic = "crew_assets/outfits/mandy_05.jpg" },
    { hash = 0x363FAAA8, name = "Blue Hoodie, Biker Shorts", pic = "crew_assets/outfits/mandy_06.jpg" },
    { hash = 0xED9ECA8E, name = "Grey Tank, Denim Shorts", pic = "crew_assets/outfits/mandy_07.jpg" },
    { hash = 0xFC115DA0, name = "Pink Top, Aviators", pic = "crew_assets/outfits/mandy_08.jpg" },
    { hash = 0xA63DB1FA, name = "Orange Tie Top, White Shorts", pic = "crew_assets/outfits/mandy_09.jpg" },
}

-- Niko's outfits: all 3 the game lists for cs_hitman, his cameo look first.
local NIKO_OUTFITS: { Outfit } = {
    { hash = 0xD02B4B9B, name = "Suede Jacket, Turtleneck", pic = "crew_assets/outfits/niko_02.jpg" },
    { hash = 0x31979DC0, name = "Track Jacket, Aviators", pic = "crew_assets/outfits/niko_01.jpg" },
    { hash = 0x028C434D, name = "Floral Shirt, Aviators", pic = "crew_assets/outfits/niko_03.jpg" },
}

local CREW: { Member } = L.fill(L.CREW, {
    {
        id = "raul",
        name = "Raul",
        model = "cs_raul", -- joaat df66ba2a, the game's own Raul
        him = "him",
        role = "Old-school professional",
        bio = "Has seen every kind of job go right and wrong. Calm under fire, "
            .. "never in a hurry, always armed.",
        face = "crew_assets/raul_face.png",
        outfits = RAUL_OUTFITS,
    },
    {
        id = "brian",
        name = "Brian",
        model = "cs_brian_heder", -- the game's own Brian Heder
        him = "him",
        role = "Keys old-timer",
        bio = "Has been moving things through the Keys since before you were born. "
            .. "Pays in favours, collects in full.",
        face = "crew_assets/brian_face.png",
        outfits = BRIAN_OUTFITS,
    },
    { id="andrea", name="Andrea", model="cs_andrea", him="her", role="Comms and disguises",
      bio="Keeps everyone on the same channel. Find her upstairs near the planning table.",
      face="crew_assets/andrea_face.png", outfits=ANDREA_OUTFITS },
    { id="karim", name="Karim", model="cs_karim", him="him", role="Tech specialist",
      bio="Usually upstairs, keeping an eye on the crew's equipment.",
      face="crew_assets/karim_face.png", outfits=KARIM_OUTFITS },
    { id="pete", name="Pilot Pete", model="cs_pilot_pete", him="him", role="Pilot",
      bio="An old friend of Brian's. Use the waypoint to find him.",
      face="crew_assets/pete_face.png", outfits=PETE_OUTFITS },
    { id="vicki", name="Vicki", model="cs_vicki", him="her", role="Port Gellhorn contact",
      bio="Knows Port Gellhorn inside out. Meet her at Delights.",
      face="crew_assets/vicki_face.png", outfits=VICKI_OUTFITS },
    { id="felipe", name="Felipe", model="cs_felipe", him="him", role="Driver",
      bio="The crew's regular driver. Find him on the ground floor.",
      face="crew_assets/felipe_face.png", outfits=FELIPE_OUTFITS },
    { id="nicole", name="Nicole", model="cs_nicole", him="her", role="Safe specialist",
      bio="A steady hand under pressure. Meet her upstairs.",
      face="crew_assets/nicole_face.png", outfits=NICOLE_OUTFITS },
    { id="drequan", name="Dre'Quan", model="cs_drequan", him="him", role="Record producer",
      bio="Runs a record label. Use the waypoint to find him.",
      face="crew_assets/drequan_face.png", outfits=DREQUAN_OUTFITS },
    { id="cal", name="Cal", model="cs_cal", him="him", role="Lookout",
      bio="Jason's buddy. Would rather stay home with a beer and the police scanner, but he always hears it first. Find him at the Rusty Anchor.",
      face="crew_assets/cal_face.png", outfits=CAL_OUTFITS },
    { id="lori", name="Lori", model="cs_lori_heder", him="her", role="Brian's wife",
      bio="Runs the house while Brian's out on the water. Usually in the yard.",
      face="crew_assets/lori_face.png", outfits=LORI_OUTFITS },
    { id="mandy", name="Mandy", model="cs_mandy", him="her", role="Brian's tenant",
      bio="Rents one of Brian's places in Key Lento. Always behind on the rent, and something in the house is always broken.",
      face="crew_assets/mandy_face.png", outfits=MANDY_OUTFITS },
    -- Niko Bellic's GTA VI cameo, credited as "The Hitman" (cs_hitman; cs_the_hitman
    -- is someone else). Calling him from his card opens the secure line (jobs).
    { id="niko", name="Niko", model="cs_hitman", him="him", role="Hitman",
      bio="Came to America chasing the dream his cousin sold him. These days he works for whoever pays, and he never misses.",
      face="crew_assets/niko_face.png", outfits=NIKO_OUTFITS,
      line=true }, -- only on the secure line for now: no place of his own yet
})

-- Natives (signatures as used by VISE's libs, or from ragetools/vi-natives) -----

return L
