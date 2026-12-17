/* Resources for MX Bike: the alert for error messages and the SIZE. */
#include "Dialogs.r"
#include "Processes.r"

resource 'ALRT' (128) {
	{ 60, 80, 170, 440 },
	128,
	{
		OK, visible, silent;
		OK, visible, silent;
		OK, visible, silent;
		OK, visible, silent
	},
	alertPositionMainScreen
};

resource 'DITL' (128) {
	{
		{ 78, 270, 98, 345 },
		Button { enabled, "OK" };

		{ 10, 70, 70, 350 },
		StaticText { disabled, "^0" };
	}
};

resource 'SIZE' (-1) {
	reserved,
	acceptSuspendResumeEvents,
	reserved,
	canBackground,
	doesActivateOnFGSwitch,
	backgroundAndForeground,
	dontGetFrontClicks,
	ignoreChildDiedEvents,
	is32BitCompatible,
	isHighLevelEventAware,
	onlyLocalHLEvents,
	notStationeryAware,
	dontUseTextEditServices,
	reserved,
	reserved,
	reserved,
	4096 * 1024,  /* preferred */
	2560 * 1024   /* minimum */
};
