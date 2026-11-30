package com.screenmotion.studio.purchase

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class TrialCopyTest {
    @Test
    fun trialPeriodsBecomeWholeDays() {
        assertEquals(3, TrialCopy.days(3, TrialCopy.Unit.DAY))
        assertEquals(7, TrialCopy.days(1, TrialCopy.Unit.WEEK))
        assertEquals(30, TrialCopy.days(1, TrialCopy.Unit.MONTH))
        assertEquals(365, TrialCopy.days(1, TrialCopy.Unit.YEAR))
        assertNull(TrialCopy.days(0, TrialCopy.Unit.DAY))
    }

    @Test
    fun sharedTemplatesAreFilledFromTheirGeneratedResourceForm() {
        assertEquals("3 days free", TrialCopy.fill("%%d days free", 3))
        assertEquals(
            "No payment now. 3 days free, then \$29.99 per year.",
            TrialCopy.fill("No payment now. %%1\$d days free, then %%2\$@ per year.", 3, "\$29.99"),
        )
        // Turkish puts the price after the period word; positional arguments keep that order.
        assertEquals(
            "Şimdi ödeme yok. 3 gün ücretsiz, sonra yıllık ₺999,99.",
            TrialCopy.fill("Şimdi ödeme yok. %%1\$d gün ücretsiz, sonra yıllık %%2\$@.", 3, "₺999,99"),
        )
    }
}
