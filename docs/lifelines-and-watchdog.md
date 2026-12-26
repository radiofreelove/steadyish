# Lifelines and the watchdog

Lifelines lists 24 US programs that help the partner, or help the household enough for the partner to notice. A robot reads their pages every Monday, because a list of closed programs is worse than no list.

## What earns a place

- It is a real organization with its own page, and we link to that page. Never to a search result, a directory or a form that collects leads.
- It is free, or it pays you. The one exception asks $39 a year after a free first group, and its card says so.
- It takes people around forty, or the card says plainly whom it leaves out.
- It is specific. "Support for families" is not a reason to call anybody.
- Nobody paid for the place. There are no affiliate links, and an organization cannot buy, sponsor or preview its card.
- We can name the catch. Every card has one, and a card without it does not pass rule 21.

A program leaves when it closes, when it starts to charge, or when it turns into something else.

## The 24 programs

| Program | Category | Its page |
| --- | --- | --- |
| Cleaning for a Reason | House and meals | [cleaningforareason.org](https://cleaningforareason.org/patients/) |
| Culinary Care | House and meals | [culinarycare.org](https://culinarycare.org/register) |
| Take Them A Meal | House and meals | [takethemameal.com](https://takethemameal.com/) |
| Dollar For | Money and bills | [dollarfor.org](https://dollarfor.org/) |
| Family Reach | Money and bills | [familyreach.org](https://familyreach.org/get-help/financial-assistance/) |
| Patient Advocate Foundation | Money and bills | [patientadvocate.org](https://www.patientadvocate.org/connect-with-services/) |
| PAN Foundation | Money and bills | [panfoundation.org](https://www.panfoundation.org/find-disease-fund/) |
| HealthWell Foundation | Money and bills | [healthwellfoundation.org](https://www.healthwellfoundation.org/disease-funds/) |
| Good Days | Money and bills | [mygooddays.org](https://mygooddays.org/patients/how-to-apply/qualify/) |
| Triage Cancer | Work and legal | [triagecancer.org](https://triagecancer.org/paid-leave-for-caregivers) |
| Cancer and Careers | Work and legal | [cancerandcareers.org](https://www.cancerandcareers.org/) |
| Corporate Angel Network | Travel and flights | [corpangelnetwork.org](https://www.corpangelnetwork.org/patient-eligibility) |
| American Cancer Society Hope Lodge | Travel and flights | [cancer.org](https://www.cancer.org/support-programs-and-services/patient-lodging/hope-lodge.html) |
| Joe's House | Travel and flights | [joeshouse.org](https://www.joeshouse.org/) |
| First Descents (Caregivers) | Resets and retreats | [firstdescents.org](https://firstdescents.org/caregiver-eligibility-criteria/) |
| Epic Experience | Resets and retreats | [epicexperience.org](https://epicexperience.org/epic-adventures/) |
| Cactus Cancer Society | Low-pressure peers | [cactuscancer.org](https://cactuscancer.org/programs/) |
| Well Spouse Association | Low-pressure peers | [wellspouse.org](https://wellspouse.org/) |
| Jack's Caregiver Coalition | Low-pressure peers | [jackscaregiverco.org](https://www.jackscaregiverco.org/programs) |
| CancerCare message boards | Low-pressure peers | [cancercare.org](https://www.cancercare.org/support_groups) |
| BMT InfoNet | Low-pressure peers | [bmtinfonet.org](https://bmtinfonet.org/) |
| Kesem | Kids at home | [kesem.org](https://www.kesem.org/programs-services/camp-kesem) |
| Bright Spot Network | Kids at home | [brightspotnetwork.org](https://www.brightspotnetwork.org/services) |
| Pickles Group | Kids at home | [picklesgroup.org](https://www.picklesgroup.org/picklesfamilies) |

The last three stay hidden until a reader turns on "I have kids at home". The full cards are in [`config/lifelines_seed.json`](../config/lifelines_seed.json). The minutes on each card are our own estimate of how long the first form takes.

A new program ships with the status "Verify on site". Only the watchdog, or a person who has looked, may call it open.

## Every Monday

`grant-watchdog.yml` runs `dart run steadyish_engine sweep`. It reads each page once and draws one of eight conclusions:

| The page | Status on the card | Does anybody get told? |
| --- | --- | --- |
| invites people to apply | Open | Only if it was closed before. Then it also becomes a story for the Weekly Drop. |
| speaks of a waitlist or a season | Waitlist / Seasonal | Yes, issue `grant-status-change` |
| says it is closed | Paused | Yes, issue `grant-status-change` |
| lists many funds with different answers | Verify on site | No |
| says nothing about applying | Verify on site | No |
| turns robots away | Verify on site | No |
| is gone, or belongs to another site now | Verify on site, after the second Monday | Yes, issue `broken-lifeline` |
| does not answer | No change | No |

Closed beats waitlist, and waitlist beats open. The word "open" alone proves nothing, so the watchdog needs a phrase such as "apply now" that is not about volunteers, jobs or donations. When a page has fewer than 200 characters of text, or looks like a test for robots, it counts as turned away.

A card that has gone 21 days without a clear answer says so in its note. The app always shows the day of the last look.

The watchdog behaves like a guest. It signs its requests as `SteadyishWatch/1.0` with a link to our methodology page, obeys `robots.txt`, waits a second between requests to the same host, and never tries to get past a login or a test.

## Studies get checked too

The same run asks Crossref whether any cited study was retracted. A Weekly Drop card on a retracted study comes down by itself. A reset stays, because the exercise may rest on more than one study, and an issue called `retraction` asks a person to decide.

## When a robot gets it wrong

It will. A page can say "apply now" for a program that ended in spring. If you see that, [open an issue](https://github.com/radiofreelove/steadyish/issues/new?template=closed_grant_or_broken_link.yml) or write to [editorial@readsteadyish.com](mailto:editorial@readsteadyish.com). A person can [change a status](human-exceptions.md) within minutes, and what we got wrong goes on [the corrections page](https://readsteadyish.com/corrections).
