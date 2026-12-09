untyped
global function AddModSettingsMenu
global function PawsFastScroll_OnWheel
global function ModSettings_AddSetting
global function ModSettings_AddEnumSetting
global function ModSettings_AddSliderSetting
global function ModSettings_AddButton
global function ModSettings_AddModTitle
global function ModSettings_AddModCategory
global function PureModulo

global function ModSettings_AddColorSetting
global function ModSettings_AddAlphaSetting
global function TryUpdateModSettingLists

// Legacy functions for backwards compatability. These will be removed eventually
global function AddConVarSetting
global function AddConVarSettingEnum
global function AddConVarSettingSlider
global function AddModSettingsButton
global function AddModTitle
global function AddModCategory

// paws.fastscroll: this file overrides Northstar.Client's ui/menu_mod_settings.nut (Ion v1.31.15_1 base).
// Changes are marked with "paws.fastscroll". The public API (ModSettings_Add* etc.) is unchanged.

const int BUTTONS_PER_PAGE = 15
const int CHAPTERS_PER_PAGE = 15

const float FS_TRACK_HEIGHT = 695.0 // keep in sync with FsTrack / FsChapterTrack in mod_settings.menu (1080p units)
const float FS_LIST_WIDTH = 1220.0 // width of the list frame, keep in sync with LabelDetails / FsListEdge
const float FS_THUMB_MIN_HEIGHT = 40.0
const float FS_WHEEL_STREAK_GAP = 0.25 // wheel events closer together than this (seconds) count as one continuous spin
const float FS_WHEEL_RAMP_SECONDS = 0.35 // every this many seconds of continuous spinning adds one more step of speed

enum eEmptySpaceType
{
	None,
	TopBar,
	BottomBar
}

struct ConVarData
{
	string displayName
	bool isEnumSetting = false
	string conVar
	string type

	string modName
	string catName
	bool isCategoryName = false
	bool isModName = false

	bool isEmptySpace = false
	int spaceType = 0

	// SLIDER BULLSHIT
	bool sliderEnabled = false
	float min = 0.0
	float max = 1.0
	float stepSize = 0.05
	bool forceClamp = false

	bool isCustomButton = false
	bool isSimpleSetting = false
	void functionref() onPress

	array<string> values
	var customMenu
	bool hasCustomMenu = false
}

struct
{
	var menu
	int scrollOffset = 0
	bool updatingList = false
	bool isOpen

	array<ConVarData> conVarList
	// if people use searches - i hate them but it'll do : )
	array<ConVarData> filteredList
	string filterText = ""
	table<int, int> enumRealValues
	table<string, bool> setFuncs
	array<var> modPanels
	array<var> resetModButtons
	array<MS_Slider> sliders
	string currentMod = ""
	string currentCat = ""
	table<string, string> previousSwitchUpdate

	// paws.fastscroll
	bool redrawQueued = false
	bool useAnalogWheel = false
	array<bool> panelHasEnum
	float thumbY = 0.0
	float lastWheelTime = -1000.0
	float spinStart = 0.0

	array<var> chapterButtons
	float chapterThumbY = 0.0
	array<int> chapterIndices // index into filteredList of every mod title row
	int chapterOffset = 0
	int forcedChapter = -1
} file

struct Color
{
	int r
	int g
	int b
	int a
}

void function AddModSettingsMenu()
{
	AddMenu( "ModSettings", $"resource/ui/menus/mod_settings.menu", InitModMenu )
}

void function InitModMenu()
{
	file.menu = GetMenu( "ModSettings" )
	// DumpStack(2)
	AddMenuFooterOption( file.menu, BUTTON_B, "#B_BUTTON_BACK", "#BACK" )
	AddMenuFooterOption( file.menu, BUTTON_X, PrependControllerPrompts( BUTTON_X, "#CLEAR_FILTERS" ), "#CLEAR_FILTERS", OnClearButtonPressed )
	AddMenuFooterOption( file.menu, BUTTON_Y, PrependControllerPrompts( BUTTON_Y, "#SEARCHBAR_LABEL" ), "#SEARCHBAR_LABEL", OnSearchFooterPressed )

	AddButtonEventHandler( Hud_GetChild( file.menu, "DummyTop" ), UIE_GET_FOCUS, OnHitDummyTop )
	AddButtonEventHandler( Hud_GetChild( file.menu, "DummyBottom" ), UIE_GET_FOCUS, OnHitDummyBottom )

	file.previousSwitchUpdate = {}

	// paws.fastscroll: Ion has analog wheel events (forwarded by our copy of _custom_codecallbacks_sh.gnut); Northstar
	// doesn't, so there the wheel button callbacks are used. Never both, or Ion would scroll twice per notch.
	table root = getroottable()
	file.useAnalogWheel = "AddCallback_InputEvent" in root

	// ///////////////////////////
	// BASE NORTHSTAR SETTINGS //
	// ///////////////////////////

	/*
	ModSettings_AddModTitle( "^FF000000EXAMPLE" )
	ModSettings_AddModCategory( "I wasted way too much time on this..." )
	ModSettings_AddButton( "This is a custom button you can click on!", void function() : ()
	{
		print( "HELLOOOOOO" )
	} )
	ModSettings_AddEnumSetting( "filter_mods", "Very Huge Enum Example", split( "Never gonna give you up Never gonna let you down Never gonna run around and desert you Never gonna make you cry Never gonna say goodbye Never gonna tell a lie and hurt you", " " ) )
*/
	// Nuke weird rui on filter switch :D
	// RuiSetString( Hud_GetRui( Hud_GetChild( file.menu, "SwtBtnShowFilter" ) ), "buttonText", "" )

	file.modPanels = GetElementsByClassname( file.menu, "ModButton" )

	AddMenuEventHandler( file.menu, eUIEvent.MENU_OPEN, OnModMenuOpened )
	AddMenuEventHandler( file.menu, eUIEvent.MENU_CLOSE, OnModMenuClosed )

	for ( int i = 0; i < BUTTONS_PER_PAGE; i++ )
		file.panelHasEnum.append( false )

	int len = file.modPanels.len()
	for ( int i = 0; i < len; i++ )
	{
		// AddButtonEventHandler( button, UIE_CHANGE, OnSettingButtonPressed  )
		// get panel
		var panel = file.modPanels[ i ]

		// reset to default nav
		var child = Hud_GetChild( panel, "BtnMod" )

		// child.SetNavUp( Hud_GetChild( file.modPanels[ int( PureModulo( i - 1, len ) ) ], "BtnMod" ) )
		// child.SetNavDown( Hud_GetChild( file.modPanels[ int( PureModulo( i + 1, len ) ) ], "BtnMod" ) )

		// Enum button nav
		child = Hud_GetChild( panel, "EnumSelectButton" )

		// child.SetNavUp( Hud_GetChild( file.modPanels[ int( PureModulo( i - 1, len ) ) ], "EnumSelectButton" ) )
		// child.SetNavDown( Hud_GetChild( file.modPanels[ int( PureModulo( i + 1, len ) ) ], "EnumSelectButton" ) )
		Hud_AddEventHandler( child, UIE_CHANGE, UpdateEnumSetting )

		// reset button nav

		child = Hud_GetChild( panel, "ResetModToDefault" )
		Hud_AddEventHandler(
			child,
			UIE_GET_FOCUS,
			void function( var child ) : ( panel )
			{
				Hud_SetColor( Hud_GetChild( panel, "ResetModImage" ), 0, 0, 0, 255 )
			}
		)
		Hud_AddEventHandler(
			child,
			UIE_LOSE_FOCUS,
			void function( var child ) : ( panel )
			{
				Hud_SetColor( Hud_GetChild( panel, "ResetModImage" ), 180, 180, 180, 180 )
			}
		)

		// child.SetNavUp( Hud_GetChild( file.modPanels[ int( PureModulo( i - 1, len ) ) ], "ResetModToDefault" ) )
		// child.SetNavDown( Hud_GetChild( file.modPanels[ int( PureModulo( i + 1, len ) ) ], "ResetModToDefault" ) )

		Hud_AddEventHandler( child, UIE_CLICK, ResetConVar )
		file.resetModButtons.append( child )

		// color nav
		child = Hud_GetChild( panel, "ColorPickerButton" )
		Hud_AddEventHandler( child, UIE_CLICK, ColorButtonPressed )
		child.SetNavUp( Hud_GetChild( file.modPanels[ int( PureModulo( i - 1, len ) ) ], "ColorPickerButton" ) )
		child.SetNavDown( Hud_GetChild( file.modPanels[ int( PureModulo( i + 1, len ) ) ], "ColorPickerButton" ) )

		// text field nav
		child = Hud_GetChild( panel, "TextEntrySetting" )

		Hud_AddEventHandler( child, UIE_LOSE_FOCUS, SendTextPanelChanges )

		// child.SetNavUp( Hud_GetChild( file.modPanels[ int( PureModulo( i - 1, len ) ) ], "TextEntrySetting" ) )
		// child.SetNavDown( Hud_GetChild( file.modPanels[ int( PureModulo( i + 1, len ) ) ], "TextEntrySetting" ) )

		child = Hud_GetChild( panel, "Slider" )

		// child.SetNavUp( Hud_GetChild( file.modPanels[ int( PureModulo( i - 1, len ) ) ], "Slider" ) )
		// child.SetNavDown( Hud_GetChild( file.modPanels[ int( PureModulo( i + 1, len ) ) ], "Slider" ) )

		file.sliders.append( MS_Slider_Setup( child ) )

		Hud_AddEventHandler( child, UIE_CHANGE, OnSliderChange )

		child = Hud_GetChild( panel, "OpenCustomMenu" )

		Hud_AddEventHandler( child, UIE_CLICK, CustomButtonPressed )
	}

	// Hud_AddEventHandler( Hud_GetChild( file.menu, "BtnModsSearch" ), UIE_LOSE_FOCUS, OnFilterTextPanelChanged )
	Hud_AddEventHandler( Hud_GetChild( file.menu, "BtnFiltersClear" ), UIE_CLICK, OnClearButtonPressed )
	// mouse delta

	Hud_AddEventHandler(
		Hud_GetChild( file.menu, "BtnModsSearch" ),
		UIE_CHANGE,
		void function( var inputField ) : ()
		{
			file.filterText = Hud_GetUTF8Text( inputField )
			OnFiltersChange()
		}
	)

	// paws.fastscroll: scrollbar drag. The handler is bound to the capture panel itself, not the whole menu.
	AddMouseMovementCaptureHandler( Hud_GetChild( file.menu, "FsCapture" ), OnScrollbarDrag )

	AddMouseMovementCaptureHandler( Hud_GetChild( file.menu, "FsChapterCapture" ), OnChapterScrollbarDrag )

	// paws.fastscroll: chapter buttons
	file.chapterButtons = GetElementsByClassname( file.menu, "ChapterButton" )
	foreach ( var chapterButton in file.chapterButtons )
		Hud_AddEventHandler( chapterButton, UIE_CLICK, OnChapterClicked )
}

// "PureModulo"
// Used instead of modulo in some places.
// Why? beacuse PureModulo loops back onto positive numbers instead of going into the negatives.
// DO NOT TOUCH.
// a / b != floor( float( a ) / b )
// int( float( a ) / b ) != floor( float( a ) / b )
// Examples:
// -1 % 5 = -1
// PureModulo( -1, 5 ) = 4
float function PureModulo( int a, int b )
{
	return b * ( ( float( a ) / b ) - floor( float( a ) / b ) )
}

void function ResetConVar( var button )
{
	ConVarData conVar = file.filteredList[ int( Hud_GetScriptID( Hud_GetParent( button ) ) ) + file.scrollOffset ]

	if ( conVar.isCategoryName )
		ShowAreYouSureDialog( "#ARE_YOU_SURE", ResetAllConVarsForModEventHandler( conVar.catName ), "#WILL_RESET_ALL_SETTINGS" )
	else
		ShowAreYouSureDialog(
			"#ARE_YOU_SURE",
			ResetConVarEventHandler( int( Hud_GetScriptID( Hud_GetParent( button ) ) ) + file.scrollOffset ),
			Localize( "#WILL_RESET_SETTING", Localize( conVar.displayName ) )
		)
}

void function ShowAreYouSureDialog( string header, void functionref() func, string details )
{
	DialogData dialogData
	dialogData.header = header
	dialogData.message = details

	AddDialogButton( dialogData, "#NO" )
	AddDialogButton( dialogData, "#YES", func )

	AddDialogFooter( dialogData, "#A_BUTTON_SELECT" )
	AddDialogFooter( dialogData, "#B_BUTTON_BACK" )

	OpenDialog( dialogData )
}

void functionref() function ResetAllConVarsForModEventHandler( string catName )
{
	return void function() : ( catName )
	{
		for ( int i = 0; i < file.conVarList.len(); i++ )
		{
			ConVarData c = file.conVarList[ i ]
			if ( c.catName != catName || c.isCategoryName || c.isEmptySpace || c.isCustomButton )
				continue
			SetConVarToDefault( c.conVar )

			int index = file.filteredList.find( c )
			if ( file.filteredList.find( c ) < 0 )
				continue

			if ( min( BUTTONS_PER_PAGE - 1, max( 0, index - file.scrollOffset ) ) == index - file.scrollOffset )
			{
				Hud_SetText(
					Hud_GetChild( file.modPanels[ index - file.scrollOffset ], "TextEntrySetting" ),
					c.isEnumSetting ? c.values[ GetConVarInt( c.conVar ) ] : GetConVarString( c.conVar )
				)
				if ( c.sliderEnabled )
					MS_Slider_SetValue( file.sliders[ index - file.scrollOffset ], GetConVarFloat( c.conVar ) )

				if ( c.isEnumSetting )
				{
					var enumButton = Hud_GetChild( file.modPanels[ index - file.scrollOffset ], "EnumSelectButton" )
					Hud_SetDialogListSelectionIndex( enumButton, GetConVarInt( c.conVar ) )
				}
			}
		}
	}
}

void functionref() function ResetConVarEventHandler( int modIndex )
{
	return void function() : ( modIndex )
	{
		ConVarData c = file.filteredList[ modIndex ]
		SetConVarToDefault( c.conVar )
		if ( min( BUTTONS_PER_PAGE - 1, max( 0, modIndex - file.scrollOffset ) ) == modIndex - file.scrollOffset )
		{
			Hud_SetText(
				Hud_GetChild( file.modPanels[ modIndex - file.scrollOffset ], "TextEntrySetting" ),
				c.isEnumSetting ? c.values[ GetConVarInt( c.conVar ) ] : GetConVarString( c.conVar )
			)
			if ( c.sliderEnabled )
				MS_Slider_SetValue( file.sliders[ modIndex - file.scrollOffset ], GetConVarFloat( c.conVar ) )
			if ( c.type == "color" )
			{
				var colorVGUI = Hud_GetChild( file.modPanels[ modIndex - file.scrollOffset ], "ColorPickerImage" )
				try
				{
					Color color = StringToColors( GetConVarString( c.conVar ) )
					Hud_SetColor( colorVGUI, color.r, color.g, color.b, color.a )
				}
				catch ( ex )
				{
					ThrowInvalidValue(
						"This setting is a color, and only accepts a four of numbers(each number should be a integer between 0 and 255) - you put something we could not parse!\n\n( Input like \"255 255 255 255\", not \""
							+ c.conVar + "\". )\n Press reset button or change the default value in mod.json. Or inform the mod author."
					)
					Hud_SetColor( colorVGUI, 0, 0, 0, 0 )
				}
			}
			if ( c.type == "alpha" )
			{
				float alpha = GetConVarFloat( c.conVar )
				Hud_SetAlpha( Hud_GetChild( file.modPanels[ modIndex - file.scrollOffset ], "ColorPickerImage" ), int( alpha * 255 ) )
			}
		}
	}
}

// //////////////////////////////////////////
// list building (runs only when the list itself changes)
// //////////////////////////////////////////

// paws.fastscroll: this is the filtering half of the old UpdateList(). Scrolling no longer calls it.
void function RebuildFilteredList()
{
	array<ConVarData> filteredList = []

	array<string> filters = split( file.filterText, "," )
	array<ConVarData> list = file.conVarList
	if ( filters.len() <= 0 )
		filters.append( "" )
	foreach ( string f in filters )
	{
		string filter = strip( f )
		string lastCatNameInFilter = ""
		string lastModNameInFilter = ""
		int curCatIndex = 0
		int curModTitleIndex = -1
		for ( int i = 0; i < list.len(); i++ )
		{
			ConVarData prev = list[ maxint( 0, i - 1 ) ]
			ConVarData c = list[ i ]
			ConVarData next = list[ minint( list.len() - 1, i + 1 ) ]
			if ( c.isEmptySpace )
				continue

			string displayName = c.displayName
			if ( c.isModName )
			{
				displayName = c.modName
				curModTitleIndex = i
			}
			if ( c.isCategoryName )
			{
				displayName = c.catName
				curCatIndex = i
			}
			if ( filter == "" || SanitizeDisplayName( Localize( displayName ) ).tolower().find( filter.tolower() ) != null )
			{
				if ( c.isModName )
				{
					lastModNameInFilter = c.modName
					array<ConVarData> modVars = GetAllVarsInMod( list, c.modName )
					if ( filteredList.len() <= 0 && modVars[ 0 ].spaceType == eEmptySpaceType.None )
						filteredList.extend( modVars.slice( 1, modVars.len() ) )
					else
						filteredList.extend( modVars )

					i += modVars.len() - 1
				}
				else if ( c.isCategoryName )
				{
					if ( lastModNameInFilter != c.modName )
					{
						array<ConVarData> modVars = GetModConVarDatas( list, curModTitleIndex )
						if ( filteredList.len() <= 0 && modVars[ 0 ].spaceType == eEmptySpaceType.None )
							filteredList.extend( modVars.slice( 1, modVars.len() ) )
						else
							filteredList.extend( modVars )

						lastModNameInFilter = c.modName
					}
					filteredList.extend( GetAllVarsInCategory( list, c.catName ) )
					i += GetAllVarsInCategory( list, c.catName ).len() - 1
					lastCatNameInFilter = c.catName
				}
				else
				{
					if ( lastModNameInFilter != c.modName )
					{
						array<ConVarData> modVars = GetModConVarDatas( list, curModTitleIndex )
						if ( filteredList.len() <= 0 && modVars[ 0 ].spaceType == eEmptySpaceType.None )
							filteredList.extend( modVars.slice( 1, modVars.len() ) )
						else
							filteredList.extend( modVars )

						lastModNameInFilter = c.modName
					}
					if ( lastCatNameInFilter != c.catName )
					{
						filteredList.extend( GetCatConVarDatas( curCatIndex ) )
						lastCatNameInFilter = c.catName
					}
					filteredList.append( c )
				}
			}
		}
		list = filteredList
		filteredList = []
	}
	filteredList = list

	file.filteredList = filteredList
	// one chapter per mod title row that survived the filter
	file.chapterIndices = []
	for ( int i = 0; i < file.filteredList.len(); i++ )
	{
		if ( file.filteredList[ i ].isModName )
			file.chapterIndices.append( i )
	}
}

// Full refresh after the list itself changed (open, search text, ...).
void function UpdateList()
{
	RebuildFilteredList()
	file.scrollOffset = minint( maxint( file.scrollOffset, 0 ), FsMaxScrollOffset() )
	RefreshAll()
}

void function RefreshAll()
{
	RefreshVisibleRows()
	UpdateScrollbar()
	UpdateChapters()
}

// paws.fastscroll: the drawing half of the old UpdateList(): bind the 15 rows to filteredList[ scrollOffset .. ]
void function RefreshVisibleRows()
{
	file.updatingList = true

	var dummyTop = Hud_GetChild( file.menu, "DummyTop" )
	var dummyBottom = Hud_GetChild( file.menu, "DummyBottom" )
	bool canScrollList = file.filteredList.len() > BUTTONS_PER_PAGE
	bool canScrollUp = file.scrollOffset > 0
	bool canScrollDown = ( file.scrollOffset + BUTTONS_PER_PAGE ) < file.filteredList.len()
	Hud_SetEnabled( dummyTop, canScrollUp )
	Hud_SetEnabled( dummyBottom, canScrollDown )

	int j = int( min( file.filteredList.len() - file.scrollOffset, BUTTONS_PER_PAGE ) )
	int len = file.modPanels.len()

	for ( int i = 0; i < BUTTONS_PER_PAGE; i++ )
	{
		Hud_SetEnabled( file.modPanels[ i ], i < j )
		Hud_SetVisible( file.modPanels[ i ], i < j )

		if ( i < j )
			SetModMenuNameText( file.modPanels[ i ] )
	}

	array<var> focusableControls
	for ( int i = 0; i < file.modPanels.len(); i++ )
	{
		if ( !Hud_IsVisible( file.modPanels[ i ] ) || !Hud_IsEnabled( file.modPanels[ i ] ) )
			continue

		var slider = Hud_GetChild( file.modPanels[ i ], "Slider" )
		var enumButton = Hud_GetChild( file.modPanels[ i ], "EnumSelectButton" )
		var customButton = Hud_GetChild( file.modPanels[ i ], "OpenCustomMenu" )

		string visibleElement = Hud_IsVisible( slider )
			? "Slider"
			: Hud_IsVisible( enumButton ) ? "EnumSelectButton" : Hud_IsVisible( customButton ) ? "OpenCustomMenu" : "TextEntrySetting"
		var current = Hud_GetChild( file.modPanels[ i ], visibleElement )
		focusableControls.append( current )
	}

	for ( int i = 0; i < focusableControls.len(); i++ )
	{
		var current = focusableControls[ i ]
		var prev = ( i > 0 ) ? focusableControls[ i - 1 ] : null
		var next = ( i < focusableControls.len() - 1 ) ? focusableControls[ i + 1 ] : null

		if ( prev != null )
			current.SetNavUp( prev )
		else
			current.SetNavUp( Hud_GetChild( file.menu, "DummyTop" ) )

		if ( next != null )
			current.SetNavDown( next )
		else
			current.SetNavDown( Hud_GetChild( file.menu, "DummyBottom" ) )
	}

	file.updatingList = false

	if ( file.conVarList.len() <= 0 )
	{
		Hud_SetVisible( Hud_GetChild( file.menu, "NoResultLabel" ), true )
		Hud_SetText( Hud_GetChild( file.menu, "NoResultLabel" ), "#NO_MODS" )
	}
	else if ( file.filteredList.len() <= 0 )
	{
		Hud_SetVisible( Hud_GetChild( file.menu, "NoResultLabel" ), true )
		Hud_SetText( Hud_GetChild( file.menu, "NoResultLabel" ), "#NO_RESULTS" )
	}
	else
	{
		Hud_Hide( Hud_GetChild( file.menu, "NoResultLabel" ) )
	}
}

// //////////////////////////////////////////
// scrolling (paws.fastscroll)
// //////////////////////////////////////////

int function FsMaxScrollOffset()
{
	return maxint( 0, file.filteredList.len() - BUTTONS_PER_PAGE )
}

float function FsScale()
{
	return GetScreenSize()[ 1 ] / 1080.0
}

// All scroll inputs end up here. The cheap part (offset, thumb) happens now, the row rebinding is coalesced
// into one redraw on the next frame, so a burst of wheel ticks or drag deltas costs a single redraw.
void function ScrollTo( int offset )
{
	int target = minint( maxint( offset, 0 ), FsMaxScrollOffset() )
	file.forcedChapter = -1
	if ( target == file.scrollOffset )
		return

	file.scrollOffset = target
	UpdateScrollbar()
	QueueRedraw()
}

void function QueueRedraw()
{
	if ( file.redrawQueued )
		return

	file.redrawQueued = true
	thread RedrawNextFrame()
}

void function RedrawNextFrame()
{
	WaitFrame()
	file.redrawQueued = false
	if ( !file.isOpen )
		return

	RefreshVisibleRows()
	UpdateChapters()
}

// Scroll immediately (controller navigation inspects the rows right after scrolling).
void function ScrollNow( int offset )
{
	file.scrollOffset = minint( maxint( offset, 0 ), FsMaxScrollOffset() )
	file.forcedChapter = -1
	RefreshAll()
}

// //////////////////////////////////////////
// wheel
// //////////////////////////////////////////

// Called by our copy of Ion's input event dispatcher for every analog wheel event. direction > 0 = wheel up.
void function PawsFastScroll_OnWheel( int direction )
{
	if ( uiGlobal.activeMenu != file.menu )
		return

	if ( direction > 0 )
		HandleWheel( -1 )
	else if ( direction < 0 )
		HandleWheel( 1 )
}

void function OnWheelUp( var button )
{
	HandleWheel( -1 )
}

void function OnWheelDown( var button )
{
	HandleWheel( 1 )
}

// direction: -1 = up, 1 = down
void function HandleWheel( int direction )
{
	// a spin lasts while events keep arriving; its speed ramps up with time (not event count, which varies by mouse)
	float now = Time()
	if ( now < file.lastWheelTime || now - file.lastWheelTime >= FS_WHEEL_STREAK_GAP )
		file.spinStart = now
	file.lastWheelTime = now

	int multiplier = 1
	if ( GetConVarInt( "paws_fastscroll_accel" ) != 0 )
		multiplier = 1 + minint( int( ( now - file.spinStart ) / FS_WHEEL_RAMP_SECONDS ), 5 )

	// wheel over the chapters list scrolls the chapters list
	if ( IsChapterFocused() )
	{
		ScrollChapters( direction * multiplier )
		return
	}

	int rows = int( clamp( GetConVarFloat( "paws_fastscroll_wheel_rows" ), 1.0, 30.0 ) )
	ScrollTo( file.scrollOffset + direction * rows * multiplier )
}

// //////////////////////////////////////////
// scrollbar
// //////////////////////////////////////////

float function FsThumbHeight()
{
	float trackHeight = FS_TRACK_HEIGHT * FsScale()
	float height = trackHeight * ( float( BUTTONS_PER_PAGE ) / float( maxint( 1, file.filteredList.len() ) ) )
	float minHeight = FS_THUMB_MIN_HEIGHT * FsScale()
	if ( height < minHeight )
		height = minHeight
	if ( height > trackHeight )
		height = trackHeight
	return height
}

// Place and size the thumb from scrollOffset.
void function UpdateScrollbar()
{
	var thumb = Hud_GetChild( file.menu, "FsThumb" )
	var capture = Hud_GetChild( file.menu, "FsCapture" )
	bool needed = file.filteredList.len() > BUTTONS_PER_PAGE
	Hud_SetVisible( thumb, needed )
	Hud_SetVisible( capture, needed )
	if ( !needed )
	{
		file.thumbY = 0.0
		return
	}

	float thumbHeight = FsThumbHeight()
	float travel = FS_TRACK_HEIGHT * FsScale() - thumbHeight
	file.thumbY = travel * float( file.scrollOffset ) / float( FsMaxScrollOffset() )

	Hud_SetHeight( thumb, int( thumbHeight ) )
	// this engine measures pin offsets "upwards", so moving down means a negative ypos (same as the old scrollbar)
	Hud_SetPos( thumb, 0, -int( file.thumbY ) )
}

// Mouse delta while the left button is held on the track.
void function OnScrollbarDrag( int deltaX, int deltaY )
{
	if ( !file.isOpen || file.filteredList.len() <= BUTTONS_PER_PAGE )
		return

	var thumb = Hud_GetChild( file.menu, "FsThumb" )
	float travel = FS_TRACK_HEIGHT * FsScale() - FsThumbHeight()
	if ( travel <= 0.0 )
		return

	file.thumbY += float( deltaY )
	if ( file.thumbY < 0.0 )
		file.thumbY = 0.0
	if ( file.thumbY > travel )
		file.thumbY = travel

	Hud_SetPos( thumb, 0, -int( file.thumbY ) )

	int newOffset = int( file.thumbY / travel * float( FsMaxScrollOffset() ) + 0.5 )
	if ( newOffset != file.scrollOffset )
	{
		file.scrollOffset = newOffset
		file.forcedChapter = -1
		QueueRedraw()
	}
}

// //////////////////////////////////////////
// chapters
// //////////////////////////////////////////

// Only counts when the chapters can actually scroll, so a short chapters list never steals the wheel from the settings.
bool function IsChapterFocused()
{
	return file.chapterIndices.len() > CHAPTERS_PER_PAGE && file.chapterButtons.contains( GetFocus() )
}

string function GetChapterLabel( int chapter )
{
	ConVarData c = file.filteredList[ file.chapterIndices[ chapter ] ]
	string label = strip( SanitizeDisplayName( Localize( c.modName ) ) )
	if ( label.len() > 34 )
		label = label.slice( 0, 32 ) + ".."
	return label
}

// The chapter that contains the top of the list.
int function GetCurrentChapter()
{
	int count = file.chapterIndices.len()
	if ( count == 0 )
		return -1

	if ( file.forcedChapter >= 0 && file.forcedChapter < count )
		return file.forcedChapter

	if ( file.filteredList.len() > BUTTONS_PER_PAGE && file.scrollOffset >= FsMaxScrollOffset() )
		return count - 1

	// a title is preceded by one spacer row, so it counts as reached when it is on the second row
	int current = 0
	for ( int i = 0; i < count; i++ )
	{
		if ( file.chapterIndices[ i ] > file.scrollOffset + 1 )
			break
		current = i
	}
	return current
}

void function UpdateChapters( bool moveThumb = true )
{
	int count = file.chapterIndices.len()
	bool show = GetConVarInt( "paws_fastscroll_chapters" ) != 0 && count > 0
	int current = GetCurrentChapter()

	// follow the list while the user isn't browsing the chapters themselves
	if ( show && current >= 0 && !IsChapterFocused() )
	{
		if ( current < file.chapterOffset )
			file.chapterOffset = current
		else if ( current >= file.chapterOffset + CHAPTERS_PER_PAGE )
			file.chapterOffset = current - CHAPTERS_PER_PAGE + 1
	}
	file.chapterOffset = minint( maxint( file.chapterOffset, 0 ), maxint( 0, count - CHAPTERS_PER_PAGE ) )

	Hud_SetVisible( Hud_GetChild( file.menu, "FsChapterBg" ), show )
	Hud_SetVisible( Hud_GetChild( file.menu, "FsChapterTrack" ), show )
	foreach ( var button in file.chapterButtons )
	{
		int chapter = file.chapterOffset + int( Hud_GetScriptID( button ) )
		bool isShown = show && chapter < count
		Hud_SetVisible( button, isShown )
		Hud_SetEnabled( button, isShown )
		if ( !isShown )
			continue

		SetButtonRuiText( button, GetChapterLabel( chapter ) )
		Hud_SetSelected( button, chapter == current )
	}

	if ( moveThumb )
		UpdateChapterScrollbar( show )
}

void function ScrollChapters( int delta )
{
	int maxOffset = maxint( 0, file.chapterIndices.len() - CHAPTERS_PER_PAGE )
	int target = minint( maxint( file.chapterOffset + delta, 0 ), maxOffset )
	if ( target == file.chapterOffset )
		return

	file.chapterOffset = target
	UpdateChapters()
}

float function FsChapterThumbHeight()
{
	float trackHeight = FS_TRACK_HEIGHT * FsScale()
	float height = trackHeight * ( float( CHAPTERS_PER_PAGE ) / float( maxint( 1, file.chapterIndices.len() ) ) )
	float minHeight = FS_THUMB_MIN_HEIGHT * FsScale()
	if ( height < minHeight )
		height = minHeight
	if ( height > trackHeight )
		height = trackHeight
	return height
}

// The chapters list has its own scrollbar so it's obvious when it can scroll. The thumb only shows when it can.
void function UpdateChapterScrollbar( bool show )
{
	var thumb = Hud_GetChild( file.menu, "FsChapterThumb" )
	var capture = Hud_GetChild( file.menu, "FsChapterCapture" )
	bool scrollable = show && file.chapterIndices.len() > CHAPTERS_PER_PAGE
	Hud_SetVisible( thumb, scrollable )
	Hud_SetVisible( capture, scrollable )
	if ( !scrollable )
	{
		file.chapterThumbY = 0.0
		return
	}

	float thumbHeight = FsChapterThumbHeight()
	float travel = FS_TRACK_HEIGHT * FsScale() - thumbHeight
	int maxOffset = file.chapterIndices.len() - CHAPTERS_PER_PAGE
	file.chapterThumbY = travel * float( file.chapterOffset ) / float( maxOffset )

	Hud_SetHeight( thumb, int( thumbHeight ) )
	Hud_SetPos( thumb, 0, -int( file.chapterThumbY ) )
}

void function OnChapterScrollbarDrag( int deltaX, int deltaY )
{
	if ( !file.isOpen || file.chapterIndices.len() <= CHAPTERS_PER_PAGE )
		return

	var thumb = Hud_GetChild( file.menu, "FsChapterThumb" )
	float travel = FS_TRACK_HEIGHT * FsScale() - FsChapterThumbHeight()
	if ( travel <= 0.0 )
		return

	file.chapterThumbY += float( deltaY )
	if ( file.chapterThumbY < 0.0 )
		file.chapterThumbY = 0.0
	if ( file.chapterThumbY > travel )
		file.chapterThumbY = travel

	Hud_SetPos( thumb, 0, -int( file.chapterThumbY ) )

	int maxOffset = file.chapterIndices.len() - CHAPTERS_PER_PAGE
	int newOffset = int( file.chapterThumbY / travel * float( maxOffset ) + 0.5 )
	if ( newOffset != file.chapterOffset )
	{
		file.chapterOffset = newOffset
		UpdateChapters( false ) // keep the thumb where the mouse put it
	}
}

void function OnChapterClicked( var button )
{
	int chapter = file.chapterOffset + int( Hud_GetScriptID( button ) )
	if ( chapter >= file.chapterIndices.len() )
		return

	// start one row above the title so its spacer/top bar shows too
	file.scrollOffset = minint( maxint( file.chapterIndices[ chapter ] - 1, 0 ), FsMaxScrollOffset() )
	file.forcedChapter = chapter
	RefreshAll()

	// the clicked button would keep the focus (and with it the mouse wheel) until something else is hovered
	FocusFirstListControl()
}

void function FocusFirstListControl()
{
	for ( int i = 0; i < file.modPanels.len(); i++ )
	{
		var panel = file.modPanels[ i ]
		if ( !Hud_IsVisible( panel ) || !Hud_IsEnabled( panel ) )
			continue

		string name = ""
		if ( Hud_IsVisible( Hud_GetChild( panel, "Slider" ) ) )
			name = "Slider"
		else if ( Hud_IsVisible( Hud_GetChild( panel, "EnumSelectButton" ) ) )
			name = "EnumSelectButton"
		else if ( Hud_IsVisible( Hud_GetChild( panel, "OpenCustomMenu" ) ) )
			name = "OpenCustomMenu"

		if ( name != "" )
		{
			Hud_SetFocused( Hud_GetChild( panel, name ) )
			return
		}
	}
}

// Position the scrollbar along the row (FsListEdge width) and fit the chapters panel between it and the screen edge.
void function LayoutChapters()
{
	float scale = FsScale()
	float inset = clamp( GetConVarFloat( "paws_fastscroll_bar_inset" ), 0.0, 800.0 )
	float edgeWidth = ( FS_LIST_WIDTH - inset ) * scale

	var edge = Hud_GetChild( file.menu, "FsListEdge" )
	Hud_SetWidth( edge, int( edgeWidth ) )

	// left side of the chapters: row start + edge width + scrollbar (24) + gap (12)
	float rowLeft = float( expect array( Hud_GetAbsPos( edge ) )[ 0 ] )
	float chaptersLeft = rowLeft + edgeWidth + ( 24.0 + 12.0 ) * scale
	// right side: keep the chapters scrollbar (16) and a margin inside the screen
	float available = float( GetScreenSize()[ 0 ] ) - chaptersLeft - ( 16.0 + 30.0 ) * scale

	float width = 300.0 * scale
	if ( rowLeft > 1.0 && available > 160.0 * scale )
	{
		width = available
		if ( width > 420.0 * scale )
			width = 420.0 * scale
	}

	Hud_SetWidth( Hud_GetChild( file.menu, "FsChapterBg" ), int( width ) )
	foreach ( var button in file.chapterButtons )
		Hud_SetWidth( button, int( width ) )
}

// the layout of freshly opened menus is only final a frame later
void function LayoutChaptersNextFrame()
{
	WaitFrame()
	if ( file.isOpen )
		LayoutChapters()
}

array<ConVarData> function GetModConVarDatas( array<ConVarData> arr, int index )
{
	if ( index <= 1 )
		return [ arr[ index - 1 ], arr[ index ], arr[ index + 1 ] ]
	return [ arr[ index - 2 ], arr[ index - 1 ], arr[ index ], arr[ index + 1 ] ]
}

array<ConVarData> function GetCatConVarDatas( int index )
{
	if ( file.conVarList[ index - 1 ].spaceType != eEmptySpaceType.None )
		return [ file.conVarList[ index ] ]
	return [ file.conVarList[ index - 1 ], file.conVarList[ index ] ]
}

array<ConVarData> function GetAllVarsInCategory( array<ConVarData> arr, string catName )
{
	array<ConVarData> vars = []
	for ( int i = 0; i < arr.len(); i++ )
	{
		ConVarData c = arr[ i ]
		if ( c.catName == catName )
		{
			vars.append( arr[ i ] )
		}
	}
	return vars
}

array<ConVarData> function GetAllVarsInMod( array<ConVarData> arr, string modName )
{
	array<ConVarData> vars = []
	for ( int i = 0; i < arr.len(); i++ )
	{
		ConVarData c = arr[ i ]
		if ( c.modName == modName )
		{
			vars.append( arr[ i ] )
		}
	}
	return vars
}

void function SetModMenuNameText( var button )
{
	int index = int( Hud_GetScriptID( button ) ) + file.scrollOffset
	ConVarData conVar = file.filteredList[ int( Hud_GetScriptID( button ) ) + file.scrollOffset ]

	var panel = file.modPanels[ int( Hud_GetScriptID( button ) ) ]

	var label = Hud_GetChild( panel, "BtnMod" )
	var textField = Hud_GetChild( panel, "TextEntrySetting" )
	var enumButton = Hud_GetChild( panel, "EnumSelectButton" )
	var resetButton = Hud_GetChild( panel, "ResetModToDefault" )
	var resetVGUI = Hud_GetChild( panel, "ResetModImage" )
	var bottomLine = Hud_GetChild( panel, "BottomLine" )
	var topLine = Hud_GetChild( panel, "TopLine" )
	var modTitle = Hud_GetChild( panel, "ModTitle" )
	var customMenuButton = Hud_GetChild( panel, "OpenCustomMenu" )
	var slider = Hud_GetChild( panel, "Slider" )
	var dropButton = Hud_GetChild( slider, "BtnDropButton" )
	var header = Hud_GetChild( panel, "Header" )

	var colorButton = Hud_GetChild( panel, "ColorPickerButton" )
	var colorVGUI = Hud_GetChild( panel, "ColorPickerImage" )

	Hud_SetVisible( slider, false )
	Hud_SetEnabled( slider, true )
	SetButtonRuiText( dropButton, conVar.displayName )
	Hud_SetVisible( header, false )

	// paws.fastscroll: rebuilding the dialog list is the slowest part of binding a row, and most rows aren't enums.
	// Only touch it when this row is an enum, or was one the last time it was bound (so its old items get cleared).
	int panelSlot = int( Hud_GetScriptID( button ) )
	if ( conVar.isEnumSetting || file.panelHasEnum[ panelSlot ] )
	{
		Hud_DialogList_RemoveListItems( enumButton )

		for ( int i = 0; i < conVar.values.len(); i++ )
			Hud_DialogList_AddListItem( enumButton, conVar.values[ i ], string( i ) )

		Hud_ChangeDialogListConVar( enumButton, conVar.conVar )

		if ( conVar.isEnumSetting )
			Hud_SetDialogListSelectionValue( enumButton, string( GetConVarInt( conVar.conVar ) ) )
	}
	file.panelHasEnum[ panelSlot ] = conVar.isEnumSetting

	Hud_SetVisible( colorButton, false )
	Hud_SetVisible( colorVGUI, false )
	Hud_SetEnabled( colorButton, false )
	Hud_SetEnabled( colorVGUI, false )

	if ( conVar.isEmptySpace )
	{
		string s = ""
		Hud_SetPos( label, 0, 0 )
		Hud_SetVisible( label, false )
		Hud_SetVisible( textField, false )
		Hud_SetVisible( enumButton, false )
		Hud_SetVisible( resetButton, false )
		Hud_SetVisible( resetVGUI, false )
		Hud_SetVisible( modTitle, false )
		Hud_SetVisible( customMenuButton, false )
		Hud_SetVisible( bottomLine, false )
		Hud_SetVisible( topLine, false )
		switch ( conVar.spaceType )
		{
			case eEmptySpaceType.TopBar:
				Hud_SetVisible( topLine, true )
				return

			case eEmptySpaceType.BottomBar:
				Hud_SetVisible( bottomLine, true )
				return

			case eEmptySpaceType.None:
				return
		}
	}

	Hud_SetVisible( textField, !conVar.isCategoryName )
	Hud_SetVisible( bottomLine, conVar.isCategoryName || conVar.spaceType == eEmptySpaceType.BottomBar )
	Hud_SetVisible( topLine, false )
	Hud_SetVisible( enumButton, !conVar.isCategoryName && conVar.isEnumSetting )
	Hud_SetVisible( modTitle, conVar.isModName )
	Hud_SetVisible( customMenuButton, false )
	float scaleX = GetScreenSize()[ 1 ] / 1080.0
	float scaleY = GetScreenSize()[ 1 ] / 1080.0
	if ( conVar.sliderEnabled )
	{
		// Hud_SetSize( slider, int( 320 * scaleX ), int( 45 * scaleY ) )
		MS_Slider s = file.sliders[ int( Hud_GetScriptID( button ) ) ]
		MS_Slider_SetMin( s, conVar.min )
		MS_Slider_SetMax( s, conVar.max )
		MS_Slider_SetStepSize( s, conVar.stepSize )
		MS_Slider_SetValue( s, GetConVarFloat( conVar.conVar ) )
		Hud_SetVisible( dropButton, true )
		Hud_SetEnabled( dropButton, true )
	}
	// else Hud_SetSize( slider, 0, int( 45 * scaleY ) )
	if ( conVar.isCustomButton )
	{
		Hud_SetVisible( label, false )
		Hud_SetVisible( textField, false )
		Hud_SetVisible( enumButton, false )
		Hud_SetVisible( resetButton, false )
		Hud_SetVisible( modTitle, false )
		Hud_SetVisible( resetVGUI, false )
		Hud_SetVisible( customMenuButton, true )
		Hud_SetText( customMenuButton, conVar.displayName )
	}
	else if ( conVar.isModName )
	{
		Hud_SetText( modTitle, conVar.modName )
		Hud_SetPos( label, 0, 0 )
		Hud_SetVisible( label, false )
		Hud_SetVisible( textField, false )
		Hud_SetVisible( enumButton, false )
		Hud_SetVisible( resetButton, false )
		Hud_SetVisible( resetVGUI, false )
		Hud_SetVisible( bottomLine, false )
		Hud_SetVisible( topLine, false )
	}
	else if ( conVar.isCategoryName )
	{
		Hud_SetVisible( header, true )
		Hud_SetText( header, conVar.catName )
		Hud_SetVisible( label, false )
		Hud_SetPos( label, 0, 0 )
		Hud_SetSize( label, int( scaleX * ( 1180 - 420 - 85 ) ), int( scaleY * 40 ) )
		Hud_SetVisible( textField, false )
		Hud_SetVisible( enumButton, false )
		Hud_SetVisible( resetButton, true )
		Hud_SetVisible( resetVGUI, true )

		Hud_SetSize( resetButton, int( scaleX * 90 ), int( scaleY * 40 ) )
	}
	else
	{
		Hud_SetVisible( slider, conVar.sliderEnabled )
		if ( conVar.type == "float" )
			Hud_SetText( textField, string( GetConVarFloat( conVar.conVar ) ) )
		else
			Hud_SetText( textField, conVar.isEnumSetting ? conVar.values[ GetConVarInt( conVar.conVar ) ] : GetConVarString( conVar.conVar ) )
		Hud_SetPos( label, int( scaleX * 25 ), 0 )
		Hud_SetText( resetButton, "" )
		if ( conVar.sliderEnabled )
			Hud_SetSize( label, int( scaleX * ( 375 + 85 ) ), int( scaleY * 40 ) )
		else
			Hud_SetSize( label, int( scaleX * ( 375 + 405 ) ), int( scaleY * 40 ) )
		if ( conVar.type == "float" )
			Hud_SetText( textField, string( GetConVarFloat( conVar.conVar ) ) )
		else
			Hud_SetText( textField, conVar.isEnumSetting ? conVar.values[ GetConVarInt( conVar.conVar ) ] : GetConVarString( conVar.conVar ) )
		Hud_SetPos( label, int( scaleX * 25 ), 0 )
		Hud_SetText( resetButton, "" )
		Hud_SetSize( resetButton, int( scaleX * 90 ), int( scaleY * 40 ) )
		if ( conVar.sliderEnabled )
		{
			Hud_SetVisible( textField, true )
			Hud_SetSize( label, int( scaleX * ( 375 + 85 ) ), int( scaleY * 40 ) )
			Hud_SetVisible( resetButton, true )
			Hud_SetVisible( resetVGUI, true )
		}
		else
		{
			Hud_SetSize( label, int( scaleX * ( 375 + 405 ) ), int( scaleY * 40 ) )
			Hud_SetVisible( textField, false )
			Hud_SetVisible( resetButton, false )
			Hud_SetVisible( resetVGUI, false )
		}

		if ( conVar.isEnumSetting )
			SetButtonRuiText( enumButton, conVar.displayName )

		Hud_SetVisible( label, false )

		// color
		if ( conVar.type == "color" )
		{
			try
			{
				Color color = StringToColors( GetConVarString( conVar.conVar ) )
				Hud_SetVisible( colorButton, true )
				Hud_SetVisible( colorVGUI, true )
				Hud_SetEnabled( colorButton, true )
				Hud_SetEnabled( colorVGUI, true )
				Hud_SetText( colorButton, conVar.displayName )
				Hud_SetSize( label, int( scaleX * ( 375 + 85 ) ), int( scaleY * 40 ) )
				Hud_SetSize( colorVGUI, int( scaleX * ( 100 ) ), int( scaleY * 30 ) )
				Hud_SetSize( colorButton, int( scaleX * ( 700 ) ), int( scaleY * 40 ) )
				Hud_SetVisible( resetButton, true )
				Hud_SetVisible( resetVGUI, true )
				Hud_SetColor( colorVGUI, color.r, color.g, color.b, color.a )
				// Hud_ColorOverTime(colorVGUI, color.r, color.g, color.b, color.a, 1, 1)
			}
			catch ( ex )
			{
				printt( ex )
				ThrowInvalidValue(
					"This setting is a color, and only accepts a four of numbers(each number should be a integer between 0 and 255) - you put something we could not parse!\n\n( Input like \"255 255 255 255\", not \""
						+ conVar.conVar + "\". )\n Press reset button or change the default value in mod.json. Or inform the mod author."
				)

				Hud_SetSize( colorVGUI, 0, int( 40 * scaleY ) )
				Hud_SetSize( colorButton, 0, int( 40 * scaleY ) )
				Hud_SetEnabled( colorButton, false )
				Hud_SetEnabled( colorVGUI, false )
				Hud_SetColor( colorVGUI, 0, 0, 0, 0 )
			}
		}
		else if ( conVar.type == "alpha" )
		{
			Hud_SetVisible( colorVGUI, true )
			Hud_SetEnabled( colorVGUI, true )
			Hud_SetSize( colorVGUI, int( scaleX * ( 20 ) ), int( scaleY * 20 ) )

			float alpha = GetConVarFloat( conVar.conVar )
			Hud_SetColor( colorVGUI, 124, 252, 0, 255 )
			Hud_SetAlpha( colorVGUI, int( alpha * 255 ) )
		}
		else
		{
			Hud_SetSize( colorVGUI, 0, int( 40 * scaleY ) )
			Hud_SetSize( colorButton, 0, int( 40 * scaleY ) )
			Hud_SetEnabled( colorButton, false )
			Hud_SetEnabled( colorVGUI, false )
			Hud_SetColor( colorVGUI, 0, 0, 0, 0 )
		}

		if ( conVar.isSimpleSetting )
		{
			Hud_SetVisible( textField, true )
			Hud_SetText( label, conVar.displayName )
			Hud_SetVisible( label, true )
		}
	}
}

void function CustomButtonPressed( var button )
{
	var panel = Hud_GetParent( button )
	ConVarData c = file.filteredList[ int( Hud_GetScriptID( panel ) ) + file.scrollOffset ]
	c.onPress()
}

void function ColorButtonPressed( var button )
{
	var panel = Hud_GetParent( button )
	ConVarData c = file.filteredList[ int( Hud_GetScriptID( panel ) ) + file.scrollOffset ]
	// c.onPress()
	// printt(c.displayName, c.type, c.conVar)

	thread OpenColorPickerMenu( c.conVar, c.displayName )
	// UpdateList()
}

void function OnModMenuOpened()
{
	if ( !file.isOpen )
	{
		file.scrollOffset = 0
		file.filterText = ""
		file.chapterOffset = 0
		file.forcedChapter = -1
		file.spinStart = 0.0
		file.lastWheelTime = -1000.0

		// paws.fastscroll: wheel buttons exist on both Northstar and Ion (Ion's own menu used them until its
		// analog-event rewrite, and that API doesn't exist on Northstar), so use them everywhere
		if ( !file.useAnalogWheel )
		{
			RegisterButtonPressedCallback( MOUSE_WHEEL_UP, OnWheelUp )
			RegisterButtonPressedCallback( MOUSE_WHEEL_DOWN, OnWheelDown )
		}
		RegisterButtonPressedCallback( MOUSE_LEFT, OnClick )

		LayoutChapters()
		thread LayoutChaptersNextFrame()
		OnFiltersChange()
		file.isOpen = true
	}

	var firstVisibleElement = null
	var firstVisiblePanel = null

	for ( int i = 0; i < file.modPanels.len(); i++ )
	{
		var firstSlider = Hud_GetChild( file.modPanels[ i ], "Slider" )
		var firstEnumButton = Hud_GetChild( file.modPanels[ i ], "EnumSelectButton" )
		var firstCustomButton = Hud_GetChild( file.modPanels[ i ], "OpenCustomMenu" )

		firstVisibleElement =
			Hud_IsVisible( firstSlider )
				? "Slider"
				: Hud_IsVisible( firstEnumButton ) ? "EnumSelectButton" : Hud_IsVisible( firstCustomButton ) ? "OpenCustomMenu" : null
		firstVisiblePanel = file.modPanels[ i ]

		if ( firstVisibleElement != null && Hud_IsVisible( firstVisiblePanel ) && Hud_IsEnabled( firstVisiblePanel ) )
			break
	}

	Hud_SetFocused( Hud_GetChild( firstVisiblePanel, firstVisibleElement ) )
}

void function OnClick( var button )
{
	if ( file.resetModButtons.contains( GetFocus() ) )
		thread CheckFocus( GetFocus() )
	if ( GetFocus() == Hud_GetChild( file.menu, "NoResultLabel" ) )
		thread CheckFocus( GetFocus() )
}

void function CheckFocus( var button )
{
	wait 0.05
	if ( file.resetModButtons.contains( GetFocus() ) )
	{
		thread ResetConVar( GetFocus() )
	}
	if ( GetFocus() == Hud_GetChild( file.menu, "NoResultLabel" ) )
		LaunchExternalWebBrowser( "https://northstar.thunderstore.io/", WEBBROWSER_FLAG_FORCEEXTERNAL )
}

void function OnFiltersChange()
{
	file.scrollOffset = 0
	file.chapterOffset = 0
	file.forcedChapter = -1

	UpdateList()
}

void function OnModMenuClosed()
{
	if ( !file.useAnalogWheel )
	{
		DeregisterButtonPressedCallback( MOUSE_WHEEL_UP, OnWheelUp )
		DeregisterButtonPressedCallback( MOUSE_WHEEL_DOWN, OnWheelDown )
	}
	DeregisterButtonPressedCallback( MOUSE_LEFT, OnClick )

	file.scrollOffset = 0
	file.isOpen = false
}

void function ModSettings_AddModTitle( string modName, int stackPos = 2 )
{
	file.currentMod = modName
	if ( file.conVarList.len() > 0 )
	{
		ConVarData catData

		catData.isEmptySpace = true
		catData.modName = file.currentMod

		file.conVarList.append( catData )
	}
	ConVarData topBar
	topBar.isEmptySpace = true
	topBar.modName = modName
	topBar.spaceType = eEmptySpaceType.TopBar

	ConVarData modData

	modData.modName = modName
	modData.displayName = modName
	modData.isModName = true

	ConVarData botBar
	botBar.isEmptySpace = true
	botBar.modName = modName
	botBar.spaceType = eEmptySpaceType.BottomBar
	file.conVarList.extend( [ topBar, modData, botBar ] )
	file.setFuncs[ expect string( getstackinfos( stackPos )[ "func" ] ) ] <- false
}

void function AddModTitle( string modName, int stackPos = 2 )
{
	ModSettings_AddModTitle( modName, stackPos + 1 )
}

void function ModSettings_AddModCategory( string catName, int stackPos = 2 )
{
	if ( !( getstackinfos( stackPos )[ "func" ] in file.setFuncs ) )
		throw getstackinfos( stackPos )[ "src" ] + " #" + getstackinfos( stackPos )[ "line" ] + "\nCannot add a category before a mod title!"

	ConVarData space
	space.isEmptySpace = true
	space.modName = file.currentMod
	space.catName = catName
	file.conVarList.append( space )

	ConVarData catData

	catData.catName = catName
	catData.displayName = catName
	catData.modName = file.currentMod
	catData.isCategoryName = true

	file.conVarList.append( catData )

	file.currentCat = catName
	file.setFuncs[ expect string( getstackinfos( stackPos )[ "func" ] ) ] = true
}

void function AddModCategory( string catName, int stackPos = 2 )
{
	ModSettings_AddModCategory( catName, stackPos + 1 )
}

void function ModSettings_AddButton( string buttonLabel, void functionref() onPress, int stackPos = 2 )
{
	if ( !( getstackinfos( stackPos )[ "func" ] in file.setFuncs ) || !file.setFuncs[ expect string( getstackinfos( stackPos )[ "func" ] ) ] )
		throw getstackinfos( stackPos )[ "src" ] + " #" + getstackinfos( stackPos )[ "line" ] + "\nCannot add a button before a category and mod title!"

	ConVarData data

	data.isCustomButton = true
	data.displayName = buttonLabel
	data.modName = file.currentMod
	data.catName = file.currentCat
	data.onPress = onPress

	file.conVarList.append( data )
}

void function AddModSettingsButton( string buttonLabel, void functionref() onPress, int stackPos = 2 )
{
	ModSettings_AddButton( buttonLabel, onPress, stackPos + 1 )
}

void function ModSettings_AddSetting( string conVar, string displayName, string type = "", int stackPos = 2 )
{
	if ( !( getstackinfos( stackPos )[ "func" ] in file.setFuncs ) || !file.setFuncs[ expect string( getstackinfos( stackPos )[ "func" ] ) ] )
		throw getstackinfos( stackPos )[ "src" ] + " #" + getstackinfos( stackPos )[ "line" ] + "\nCannot add a setting before a category and mod title!"
	ConVarData data

	data.catName = file.currentCat
	data.conVar = conVar
	data.modName = file.currentMod
	data.displayName = displayName
	data.type = type
	data.isSimpleSetting = true

	file.conVarList.append( data )
}

void function AddConVarSetting( string conVar, string displayName, string type = "", int stackPos = 2 )
{
	ModSettings_AddSetting( conVar, displayName, type, stackPos + 1 )
}

void function ModSettings_AddColorSetting( string conVar, string buttonLabel, void functionref() onPress = null, int stackPos = 2 )
{
	if ( !( getstackinfos( stackPos )[ "func" ] in file.setFuncs ) || !file.setFuncs[ expect string( getstackinfos( stackPos )[ "func" ] ) ] )
		throw getstackinfos( stackPos )[ "src" ] + " #" + getstackinfos( stackPos )[ "line" ] + "\nCannot add a button before a category and mod title!"

	ConVarData data

	data.conVar = conVar
	data.type = "color"
	data.displayName = buttonLabel
	data.modName = file.currentMod
	data.catName = file.currentCat
	data.onPress = onPress
	data.isSimpleSetting = false

	file.conVarList.append( data )
}

void function ModSettings_AddAlphaSetting( string conVar, string displayName, int stackPos = 2 )
{
	if ( !( getstackinfos( stackPos )[ "func" ] in file.setFuncs ) || !file.setFuncs[ expect string( getstackinfos( stackPos )[ "func" ] ) ] )
		throw getstackinfos( stackPos )[ "src" ] + " #" + getstackinfos( stackPos )[ "line" ] + "\nCannot add a button before a category and mod title!"

	ConVarData data

	data.catName = file.currentCat
	data.conVar = conVar
	data.modName = file.currentMod
	data.displayName = displayName
	data.type = "alpha"
	data.sliderEnabled = true
	data.forceClamp = false
	data.min = 0
	data.max = 1
	data.stepSize = 0.05

	file.conVarList.append( data )
}

void function ModSettings_AddSliderSetting( string conVar, string displayName, float min = 0.0, float max = 1.0, float stepSize = 0.1, bool forceClamp = false, int stackPos = 2 )
{
	if ( !( getstackinfos( stackPos )[ "func" ] in file.setFuncs ) || !file.setFuncs[ expect string( getstackinfos( stackPos )[ "func" ] ) ] )
		throw getstackinfos( stackPos )[ "src" ] + " #" + getstackinfos( stackPos )[ "line" ] + "\nCannot add a setting before a category and mod title!"
	ConVarData data

	data.catName = file.currentCat
	data.conVar = conVar
	data.modName = file.currentMod
	data.displayName = displayName
	data.type = "float"
	data.sliderEnabled = true
	data.forceClamp = false
	data.min = min
	data.max = max
	data.stepSize = stepSize

	file.conVarList.append( data )
}

void function AddConVarSettingSlider( string conVar, string displayName, float min = 0.0, float max = 1.0, float stepSize = 0.1, bool forceClamp = false, int stackPos = 2 )
{
	ModSettings_AddSliderSetting( conVar, displayName, min, max, stepSize, forceClamp, stackPos + 1 )
}

void function ModSettings_AddEnumSetting( string conVar, string displayName, array<string> values, int stackPos = 2 )
{
	if ( !( getstackinfos( stackPos )[ "func" ] in file.setFuncs ) || !file.setFuncs[ expect string( getstackinfos( stackPos )[ "func" ] ) ] )
		throw getstackinfos( stackPos )[ "src" ] + " #" + getstackinfos( stackPos )[ "line" ] + "\nCannot add a setting before a category and mod title!"
	ConVarData data

	data.catName = file.currentCat
	data.modName = file.currentMod
	data.conVar = conVar
	data.displayName = displayName
	data.values = values
	data.isEnumSetting = true
	data.min = 0
	data.max = values.len() - 1.0
	data.sliderEnabled = values.len() > 2
	data.forceClamp = true
	data.stepSize = 1

	file.conVarList.append( data )
}

void function AddConVarSettingEnum( string conVar, string displayName, array<string> values, int stackPos = 2 )
{
	ModSettings_AddEnumSetting( conVar, displayName, values, stackPos + 1 )
}

void function OnSliderChange( var button )
{
	if ( file.updatingList )
		return
	var panel = Hud_GetParent( button )
	ConVarData c = file.filteredList[ int( Hud_GetScriptID( panel ) ) + file.scrollOffset ]
	var textPanel = Hud_GetChild( panel, "TextEntrySetting" )

	if ( c.isEnumSetting )
	{
		int val = int( RoundToNearestInt( Hud_SliderControl_GetCurrentValue( button ) ) )
		SetConVarInt( c.conVar, val )
		Hud_SetText( textPanel, ( c.values[ GetConVarInt( c.conVar ) ] ) )
		MS_Slider_SetValue( file.sliders[ int( Hud_GetScriptID( Hud_GetParent( textPanel ) ) ) ], float( val ) )

		return
	}
	float val = Hud_SliderControl_GetCurrentValue( button )
	if ( c.forceClamp )
	{
		int mod = int( RoundToNearestInt( val % c.stepSize / c.stepSize ) )
		val = ( int( val / c.stepSize ) + mod ) * c.stepSize
	}
	SetConVarFloat( c.conVar, val )
	MS_Slider_SetValue( file.sliders[ int( Hud_GetScriptID( Hud_GetParent( textPanel ) ) ) ], val )

	// paws.fastscroll: the scrollbar position setting lives in this menu, so apply it right away
	if ( c.conVar == "paws_fastscroll_bar_inset" )
		LayoutChapters()

	Hud_SetText( textPanel, string( GetConVarFloat( c.conVar ) ) )

	if ( c.type == "alpha" )
	{
		var colorVGUI = Hud_GetChild( Hud_GetParent( textPanel ), "ColorPickerImage" )

		float alpha = GetConVarFloat( c.conVar )
		Hud_SetAlpha( colorVGUI, int( alpha * 255 ) )
	}
}

void function SendTextPanelChanges( var textPanel )
{
	ConVarData c = file.filteredList[ int( Hud_GetScriptID( Hud_GetParent( textPanel ) ) ) + file.scrollOffset ]
	var colorButton = Hud_GetChild( Hud_GetParent( textPanel ), "ColorPickerButton" )
	var colorVGUI = Hud_GetChild( Hud_GetParent( textPanel ), "ColorPickerImage" )

	if ( c.conVar == "" )
		return
	// enums don't need to do this
	if ( !c.isEnumSetting )
	{
		string newSetting = Hud_GetUTF8Text( textPanel )

		switch ( c.type )
		{
			case "int":
				try
				{
					SetConVarInt( c.conVar, newSetting.tointeger() )
				}
				catch ( ex )
				{
					ThrowInvalidValue( "This setting is an integer, and only accepts whole numbers." )
					Hud_SetText( textPanel, GetConVarString( c.conVar ) )
				}
				break

			case "bool":
				if ( newSetting != "0" && newSetting != "1" )
				{
					ThrowInvalidValue( "This setting is a boolean, and only accepts values of 0 or 1." )

					// set back to previous value : )
					Hud_SetText( textPanel, string( GetConVarBool( c.conVar ) ) )

					break
				}
				SetConVarBool( c.conVar, newSetting == "1" )
				break

			case "float":
				try
				{
					SetConVarFloat( c.conVar, newSetting.tofloat() )
				}
				catch ( ex )
				{
					printt( ex )
					ThrowInvalidValue( "This setting is a float, and only accepts a number - we could not parse this!\n\n( Use \".\" for the floating point, not \",\". )" )
				}
				if ( c.sliderEnabled )
				{
					var panel = Hud_GetParent( textPanel )
					MS_Slider s = file.sliders[ int( Hud_GetScriptID( panel ) ) ]

					MS_Slider_SetValue( s, GetConVarFloat( c.conVar ) )
				}
				break

			case "float2":
				try
				{
					array<string> split = split( newSetting, " " )
					if ( split.len() != 2 )
					{
						ThrowInvalidValue( "This setting is a float2, and only accepts a pair of numbers - you put in " + split.len() + "!" )
						Hud_SetText( textPanel, GetConVarString( c.conVar ) )
						break
					}
					vector settingTest = < split[ 0 ].tofloat(), split[ 1 ].tofloat(), 0 >

					SetConVarString( c.conVar, newSetting )
				}
				catch ( ex )
				{
					ThrowInvalidValue(
						"This setting is a float2, and only accepts a pair of numbers - you put something we could not parse!\n\n( Use \".\" for the floating point, not \",\". )"
					)
					Hud_SetText( textPanel, GetConVarString( c.conVar ) )
				}
				break
				// idk sometimes it's called Float3 most of the time it's called vector, I am not complaining.

			case "vector":
			case "float3":
				try
				{
					array<string> split = split( newSetting, " " )
					if ( split.len() != 3 )
					{
						ThrowInvalidValue( "This setting is a float3, and only accepts a trio of numbers - you put in " + split.len() + "!" )
						Hud_SetText( textPanel, GetConVarString( c.conVar ) )
						break
					}
					vector settingTest = < split[ 0 ].tofloat(), split[ 1 ].tofloat(), 0 >

					SetConVarString( c.conVar, newSetting )
				}
				catch ( ex )
				{
					ThrowInvalidValue(
						"This setting is a float3, and only accepts a trio of numbers - you put something we could not parse!\n\n( Use \".\" for the floating point, not \",\". )"
					)
					Hud_SetText( textPanel, GetConVarString( c.conVar ) )
				}
				break

			case "color":
				try
				{
					array<string> split = split( newSetting, " " )
					if ( split.len() < 3 || split.len() > 4 )
					{
						throw ""
					}

					array<int> color
					string clampedNewSetting = ""
					foreach ( string val in split )
					{
						int c = int( clamp( val.tointeger(), 0, 255 ) )
						color.append( c )

						clampedNewSetting += c + " "
					}

					if ( split.len() == 3 )
					{
						color.append( 255 )
						clampedNewSetting += " 255"
					}

					Hud_SetColor( colorVGUI, color[ 0 ], color[ 1 ], color[ 2 ], color[ 3 ] )
					Hud_SetText( textPanel, clampedNewSetting )
					SetConVarString( c.conVar, clampedNewSetting )
				}
				catch ( ex )
				{
					Color color = StringToColors( GetConVarString( c.conVar ) )
					Hud_SetText( textPanel, GetConVarString( c.conVar ) )
					Hud_SetColor( colorVGUI, color.r, color.g, color.b, color.a )

					printt( "Failed to send textField change, because:" + ex )
					ThrowInvalidValue(
						"This setting is a color, and only accepts a four of numbers(each number should be a integer between 0 and 255) - you put something we could not parse!\n\n( Input like \"255 255 255 255\", not \""
							+ newSetting + "\". )"
					)
				}
				break

			case "alpha":
				try
				{
					float alpha = clamp( newSetting.tofloat(), 0, 1.0 )

					Hud_SetAlpha( colorVGUI, int( alpha * 255 ) )
					SetConVarFloat( c.conVar, alpha )
				}
				catch ( ex )
				{
					printt( ex )
					ThrowInvalidValue(
						"This setting is a alpha(float), and only accepts a number - we could not parse this!\n\n( Use \".\" for the floating point, not \",\". )"
					)
				}

				if ( c.sliderEnabled )
				{
					var panel = Hud_GetParent( textPanel )
					MS_Slider s = file.sliders[ int( Hud_GetScriptID( panel ) ) ]

					MS_Slider_SetValue( s, GetConVarFloat( c.conVar ) )
				}
				break

			default:
				SetConVarString( c.conVar, newSetting )
				break
		}
	}
	else
		Hud_SetText( textPanel, Localize( c.values[ GetConVarInt( c.conVar ) ] ) )
}

void function ThrowInvalidValue( string desc )
{
	DialogData dialogData
	dialogData.header = "Invalid Value"
	dialogData.image = $"ui/menu/common/dialog_error"
	dialogData.message = desc
	AddDialogButton( dialogData, "#OK" )
	OpenDialog( dialogData )
}

void function UpdateEnumSetting( var button )
{
	int scriptId = int( Hud_GetScriptID( Hud_GetParent( button ) ) )
	ConVarData c = file.filteredList[ scriptId + file.scrollOffset ]

	var panel = file.modPanels[ scriptId ]

	var textPanel = Hud_GetChild( panel, "TextEntrySetting" )

	string selectionVal = Hud_GetDialogListSelectionValue( button )

	// file.previousSwitchUpdate = { c.conVar, selectionVal }

	SetConVarString( c.conVar, selectionVal )

	// paws.fastscroll: the "Chapters" setting lives in this menu, so apply it right away
	UpdateChapters()
}

void function OnClearButtonPressed( var button )
{
	file.filterText = ""
	Hud_SetText( Hud_GetChild( file.menu, "BtnModsSearch" ), "" )

	OnFiltersChange()
}

void function OnSearchFooterPressed( var button )
{
	var search = Hud_GetChild( file.menu, "BtnModsSearch" )
	Hud_SetFocused( search )
}

string function SanitizeDisplayName( string displayName )
{
	array<string> parts = split( displayName, "^" )
	string result = ""
	if ( parts.len() == 1 )
		return parts[ 0 ]
	foreach ( string p in parts )
	{
		if ( p == "" )
		{
			result += "^"
			continue
		}
		int i = 0
		for ( i = 0; i < 8 && i < p.len(); i++ )
		{
			var c = p[ i ]
			if ( ( c < 'a' || c > 'f' ) && ( c < 'A' || c > 'F' ) && ( c < '0' || c > '9' ) )
				break
		}
		if ( i == 0 )
			result += p
		else
			result += p.slice( i, p.len() )
	}
	return result
}

void function OnHitDummyTop( var button )
{
	file.scrollOffset -= 1

	if ( file.scrollOffset < 0 )
	{
		// was at top already
		file.scrollOffset = 0
		// Find first visible/enabled panel
		var firstVisibleElement = null
		var firstVisiblePanel = null
		for ( int i = 0; i < file.modPanels.len(); i++ )
		{
			var firstSlider = Hud_GetChild( file.modPanels[ i ], "Slider" )
			var firstEnumButton = Hud_GetChild( file.modPanels[ i ], "EnumSelectButton" )
			var firstCustomButton = Hud_GetChild( file.modPanels[ i ], "OpenCustomMenu" )

			firstVisibleElement =
				Hud_IsVisible( firstSlider )
					? "Slider"
					: Hud_IsVisible( firstEnumButton ) ? "EnumSelectButton" : Hud_IsVisible( firstCustomButton ) ? "OpenCustomMenu" : null
			firstVisiblePanel = file.modPanels[ i ]

			if ( firstVisibleElement != null && Hud_IsVisible( firstVisiblePanel ) && Hud_IsEnabled( firstVisiblePanel ) )
				break
		}
		Hud_SetFocused( Hud_GetChild( firstVisiblePanel, firstVisibleElement ) )
	}
	else
	{
		// only update if list position changed
		file.forcedChapter = -1
		RefreshAll()

		// Find first visible/enabled panel AFTER update
		var firstVisibleElement = null
		var firstVisiblePanel = null
		for ( int i = 0; i < file.modPanels.len(); i++ )
		{
			var firstSlider = Hud_GetChild( file.modPanels[ i ], "Slider" )
			var firstEnumButton = Hud_GetChild( file.modPanels[ i ], "EnumSelectButton" )
			var firstCustomButton = Hud_GetChild( file.modPanels[ i ], "OpenCustomMenu" )

			firstVisibleElement =
				Hud_IsVisible( firstSlider )
					? "Slider"
					: Hud_IsVisible( firstEnumButton ) ? "EnumSelectButton" : Hud_IsVisible( firstCustomButton ) ? "OpenCustomMenu" : null
			firstVisiblePanel = file.modPanels[ i ]

			if ( firstVisibleElement != null && Hud_IsVisible( firstVisiblePanel ) && Hud_IsEnabled( firstVisiblePanel ) )
				break
		}
		Hud_SetFocused( Hud_GetChild( firstVisiblePanel, firstVisibleElement ) )
	}
}

void function OnHitDummyBottom( var button )
{
	file.scrollOffset += 1

	int maxOffset = max( 0, file.filteredList.len() - BUTTONS_PER_PAGE ).tointeger()
	if ( file.scrollOffset > maxOffset )
	{
		// was at bottom already
		file.scrollOffset = maxOffset
		// Find last visible/enabled panel
		var lastVisibleElement = null
		var lastVisiblePanel = null
		for ( int i = file.modPanels.len() - 1; i >= 0; i-- )
		{
			var lastSlider = Hud_GetChild( file.modPanels[ i ], "Slider" )
			var lastEnumButton = Hud_GetChild( file.modPanels[ i ], "EnumSelectButton" )
			var lastCustomButton = Hud_GetChild( file.modPanels[ i ], "OpenCustomMenu" )

			lastVisibleElement =
				Hud_IsVisible( lastSlider ) ? "Slider" : Hud_IsVisible( lastEnumButton ) ? "EnumSelectButton" : Hud_IsVisible( lastCustomButton ) ? "OpenCustomMenu" : null
			lastVisiblePanel = file.modPanels[ i ]

			if ( lastVisibleElement != null && Hud_IsVisible( lastVisiblePanel ) && Hud_IsEnabled( lastVisiblePanel ) )
				break
		}
		Hud_SetFocused( Hud_GetChild( lastVisiblePanel, lastVisibleElement ) )
	}
	else
	{
		// only update if list position changed
		file.forcedChapter = -1
		RefreshAll()

		// Find last visible/enabled panel AFTER update
		var lastVisibleElement = null
		var lastVisiblePanel = null
		for ( int i = file.modPanels.len() - 1; i >= 0; i-- )
		{
			var lastSlider = Hud_GetChild( file.modPanels[ i ], "Slider" )
			var lastEnumButton = Hud_GetChild( file.modPanels[ i ], "EnumSelectButton" )
			var lastCustomButton = Hud_GetChild( file.modPanels[ i ], "OpenCustomMenu" )

			lastVisibleElement =
				Hud_IsVisible( lastSlider ) ? "Slider" : Hud_IsVisible( lastEnumButton ) ? "EnumSelectButton" : Hud_IsVisible( lastCustomButton ) ? "OpenCustomMenu" : null
			lastVisiblePanel = file.modPanels[ i ]

			if ( lastVisibleElement != null && Hud_IsVisible( lastVisiblePanel ) && Hud_IsEnabled( lastVisiblePanel ) )
				break
		}
		Hud_SetFocused( Hud_GetChild( lastVisiblePanel, lastVisibleElement ) )
	}
}
Color function StringToColors( string colorString, string delimiter = " " )
{
	Color color
	array<string> tokens = split( colorString, " " )
	if ( tokens.len() < 3 || tokens.len() > 4 )
	{
		throw "The length of tokens should be 3 or 4, but it is " + tokens.len()
	}

	color.r = int( clamp( int( tokens[ 0 ] ), 0, 255 ) )
	color.g = int( clamp( int( tokens[ 1 ] ), 0, 255 ) )
	color.b = int( clamp( int( tokens[ 2 ] ), 0, 255 ) )

	if ( tokens.len() == 4 )
		color.a = int( clamp( int( tokens[ 3 ] ), 0, 255 ) )
	else
		color.a = 255

	return color
}

void function TryUpdateModSettingLists()
{
	// paws.fastscroll: the list itself didn't change, only values, so just rebind the visible rows
	if ( file.menu == null || file.filteredList.len() == 0 )
		return

	RefreshVisibleRows()
}
