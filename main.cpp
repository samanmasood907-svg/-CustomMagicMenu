#include <vector>
#include <string>

extern "C" {
    void scriptRegister(void* module, void(*LP_SCRIPT_MAIN)());
    void scriptUnregister(void* module);
    void scriptWait(unsigned long time);
    unsigned long long* getGlobalPtr(int globalId);
    void nativeInit(unsigned long long hash);
    void nativePush64(unsigned long long val);
    unsigned long long* nativeCall();
}

template <typename T>
void Push(T val) {
    unsigned long long v = 0;
    *reinterpret_cast<T*>(&v) = val;
    nativePush64(v);
}

int PLAYER_PED_ID() {
    nativeInit(0xD80958FC74E988A6);
    return *reinterpret_cast<int*>(nativeCall());
}

void GET_ENTITY_COORDS(int entity, float* x, float* y, float* z) {
    nativeInit(0x3FEF770D40960D5A);
    Push(entity);
    Push(true);
    float* res = reinterpret_cast<float*>(nativeCall());
    *x = res[0]; *y = res[2]; *z = res[4];
}

float GET_ENTITY_HEADING(int entity) {
    nativeInit(0xE83D4F9BA2A38914);
    Push(entity);
    return *reinterpret_cast<float*>(nativeCall());
}

unsigned int GET_HASH_KEY(const char* str) {
    nativeInit(0xD24D37CC275948CC);
    Push(str);
    return *reinterpret_cast<unsigned int*>(nativeCall());
}

void REQUEST_MODEL(unsigned int model) {
    nativeInit(0x963D27A58DF860AC);
    Push(model);
    nativeCall();
}

bool HAS_MODEL_LOADED(unsigned int model) {
    nativeInit(0x98A4EB5D89A0C952);
    Push(model);
    return *reinterpret_cast<bool*>(nativeCall());
}

int CREATE_VEHICLE(unsigned int model, float x, float y, float z, float heading) {
    nativeInit(0xAF35D0D2583051B0);
    Push(model); Push(x); Push(y); Push(z); Push(heading);
    Push(true); Push(false); Push(false);
    return *reinterpret_cast<int*>(nativeCall());
}

void SET_PED_INTO_VEHICLE(int ped, int veh, int seat) {
    nativeInit(0xF75B0D629E1C063D);
    Push(ped); Push(veh); Push(seat);
    nativeCall();
}

void SET_MODEL_AS_NO_LONGER_NEEDED(unsigned int model) {
    nativeInit(0xE532F5D78798DAAB);
    Push(model);
    nativeCall();
}

bool IS_CONTROL_JUST_PRESSED(int pad, int control) {
    nativeInit(0x580417101DDB492F);
    Push(pad); Push(control);
    return *reinterpret_cast<bool*>(nativeCall());
}

bool IS_CONTROL_PRESSED(int pad, int control) {
    nativeInit(0xF3A21BCD95725A4A);
    Push(pad); Push(control);
    return *reinterpret_cast<bool*>(nativeCall());
}

void DrawRect(float x, float y, float w, float h, int r, int g, int b, int a) {
    nativeInit(0x3A618A217E5154F0);
    Push(x); Push(y); Push(w); Push(h);
    Push(r); Push(g); Push(b); Push(a); Push(false);
    nativeCall();
}

void DrawTextUI(const char* text, float x, float y, float scale, int r, int g, int b, int a) {
    nativeInit(0x66E0276CC5F6B9DA); Push(0); nativeCall();
    nativeInit(0x07C837F9A01C34C9); Push(scale); Push(scale); nativeCall();
    nativeInit(0xBE6B23FFA53FB442); Push(r); Push(g); Push(b); Push(a); nativeCall();
    nativeInit(0x25FBB336DF1804CB); Push("STRING"); nativeCall();
    nativeInit(0x6C188BE134E074AA); Push(text); nativeCall();
    nativeInit(0xCD015E5BB0D96A57); Push(x); Push(y); nativeCall();
}

struct CustomCar {
    const char* displayName;
    const char* spawnCode;
};

std::vector<CustomCar> customCars = {
    // {"Navê Sayarayê", "spawn_code"},
};

void SpawnCustomCar(const char* modelName) {
    unsigned int hash = GET_HASH_KEY(modelName);
    REQUEST_MODEL(hash);
    int tries = 0;
    while (!HAS_MODEL_LOADED(hash) && tries < 60) {
        scriptWait(10);
        tries++;
    }
    if (HAS_MODEL_LOADED(hash)) {
        int ped = PLAYER_PED_ID();
        float x, y, z;
        GET_ENTITY_COORDS(ped, &x, &y, &z);
        float heading = GET_ENTITY_HEADING(ped);
        int veh = CREATE_VEHICLE(hash, x, y, z, heading);
        SET_PED_INTO_VEHICLE(ped, veh, -1);
        SET_MODEL_AS_NO_LONGER_NEEDED(hash);
    }
}

enum MenuPage { PAGE_MAIN, PAGE_SPAWN, PAGE_ONLINE };
bool menuOpen = false;
MenuPage currentPage = PAGE_MAIN;
int selection = 0;
bool mpVehiclesUnlocked = false;

void ScriptMain() {
    while (true) {
        if ((IS_CONTROL_PRESSED(0, 44) && IS_CONTROL_JUST_PRESSED(0, 174)) || IS_CONTROL_JUST_PRESSED(0, 289)) {
            menuOpen = !menuOpen;
            selection = 0;
            currentPage = PAGE_MAIN;
        }

        if (menuOpen) {
            int maxItems = 0;
            if (currentPage == PAGE_MAIN) maxItems = 2;
            else if (currentPage == PAGE_SPAWN) maxItems = customCars.empty() ? 1 : (int)customCars.size();
            else if (currentPage == PAGE_ONLINE) maxItems = 2;

            if (IS_CONTROL_JUST_PRESSED(0, 172)) {
                selection = (selection - 1 + maxItems) % maxItems;
            }
            if (IS_CONTROL_JUST_PRESSED(0, 173)) {
                selection = (selection + 1) % maxItems;
            }
            if (IS_CONTROL_JUST_PRESSED(0, 177)) {
                if (currentPage == PAGE_MAIN) menuOpen = false;
                else { currentPage = PAGE_MAIN; selection = 0; }
            }

            DrawRect(0.15f, 0.12f, 0.24f, 0.06f, 15, 15, 15, 235);
            const char* title = "MAGIC MENU";
            if (currentPage == PAGE_SPAWN) title = "SPAWN";
            else if (currentPage == PAGE_ONLINE) title = "GTA ONLINE";
            DrawTextUI(title, 0.04f, 0.10f, 0.45f, 255, 200, 0, 255);

            for (int i = 0; i < maxItems; i++) {
                float yPos = 0.17f + (i * 0.04f);
                bool isSel = (i == selection);
                DrawRect(0.15f, yPos, 0.24f, 0.038f, isSel ? 255 : 0, isSel ? 200 : 0, 0, 200);

                const char* label = "";
                if (currentPage == PAGE_MAIN) {
                    label = (i == 0) ? "Spawn >" : "GTA Online >";
                } else if (currentPage == PAGE_SPAWN) {
                    if (customCars.empty()) label = "No Cars Added Yet";
                    else label = customCars[i].displayName;
                } else if (currentPage == PAGE_ONLINE) {
                    if (i == 0) label = mpVehiclesUnlocked ? "MP Vehicles: ON" : "Unlock MP Vehicles";
                    else label = "Online Mode Active";
                }
                DrawTextUI(label, 0.04f, yPos - 0.015f, 0.35f, isSel ? 0 : 255, isSel ? 0 : 255, isSel ? 0 : 255, 255);
            }

            if (IS_CONTROL_JUST_PRESSED(0, 176)) {
                if (currentPage == PAGE_MAIN) {
                    currentPage = (selection == 0) ? PAGE_SPAWN : PAGE_ONLINE;
                    selection = 0;
                } else if (currentPage == PAGE_SPAWN) {
                    if (!customCars.empty()) {
                        SpawnCustomCar(customCars[selection].spawnCode);
                    }
                } else if (currentPage == PAGE_ONLINE) {
                    if (selection == 0) {
                        mpVehiclesUnlocked = !mpVehiclesUnlocked;
                        *getGlobalPtr(4540731) = mpVehiclesUnlocked ? 1 : 0;
                    }
                }
            }
        }
        scriptWait(0);
    }
}

__attribute__((constructor))
void DllMain() {
    scriptRegister(nullptr, ScriptMain);
}
