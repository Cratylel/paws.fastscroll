untyped

global function PawsFastScroll_AddModSettings

void function PawsFastScroll_AddModSettings()
{
	ModSettings_AddModTitle( "paws.fastscroll" )
	ModSettings_AddModCategory( "Scrolling" )
	ModSettings_AddSliderSetting( "paws_fastscroll_wheel_rows", "Rows per wheel tick", 1.0, 15.0, 1.0 )
	ModSettings_AddEnumSetting( "paws_fastscroll_accel", "Wheel acceleration", [ "Off", "On" ] )
	ModSettings_AddModCategory( "Layout" )
	ModSettings_AddSliderSetting( "paws_fastscroll_bar_inset", "Move scrollbar left (px)", 0.0, 800.0, 10.0 )
	ModSettings_AddModCategory( "Chapters" )
	ModSettings_AddEnumSetting( "paws_fastscroll_chapters", "Chapters list", [ "Hidden", "Shown" ] )
}
