// Development-only reference runner using upstream Recast/Detour APIs.
// No upstream navigation code is copied into this harness.
#include "Recast.h"
#include "DetourNavMesh.h"
#include "DetourNavMeshBuilder.h"
#include "DetourNavMeshQuery.h"
#include <algorithm>
#include <array>
#include <cmath>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <memory>
#include <stdexcept>
#include <vector>

struct Query { float a[3], b[3], projection, cost; int blocked; };
void require(bool value, const char* message) { if (!value) throw std::runtime_error(message); }
void point(const float* v) { std::cout << '[' << v[0] << ',' << v[1] << ',' << v[2] << ']'; }
int quantize(double value, bool up) {
  const double rounded=std::round(value);
  if (std::abs(value-rounded)<=1e-9) value=rounded;
  return int(up ? std::ceil(value) : std::floor(value));
}

int main(int argc, char** argv) try {
  require(argc==2,"Expected fixture input file");
  std::ifstream input(argv[1]);
  require(bool(input),"Cannot read fixture");
  double cs,ch,height,climb,slope,radius,contour,detailDistance,detailError;
  int minArea,mergeArea,nvp;
  input>>cs>>ch>>height>>climb>>slope>>radius>>minArea>>mergeArea>>nvp>>contour>>detailDistance>>detailError;
  int triangleCount; input>>triangleCount;
  require(triangleCount>0 && triangleCount<=100000,"Invalid triangle count");
  std::vector<float> vertices(triangleCount*9);
  std::vector<int> indices(triangleCount*3);
  for (float& v:vertices) input>>v;
  for (int i=0;i<int(indices.size());++i) indices[i]=i;
  struct Box { float low[3],high[3]; int area; };
  int count; input>>count; std::vector<Box> boxes(count);
  for (auto& box:boxes) { for (float& v:box.low) input>>v; for (float& v:box.high) input>>v; input>>box.area; }
  input>>count;
  std::vector<float> offVerts(count*6),offRadii(count);
  std::vector<unsigned char> offDirections(count),offAreas(count,1);
  std::vector<unsigned short> offFlags(count,1);
  for (int i=0;i<count;++i) { for(int j=0;j<6;++j) input>>offVerts[i*6+j]; input>>offRadii[i]; int d; input>>d; offDirections[i]=d ? DT_OFFMESH_CON_BIDIR : 0; }
  int queryCount; input>>queryCount; std::vector<Query> queries(queryCount);
  for (auto& q:queries) { for(float& v:q.a) input>>v; for(float& v:q.b) input>>v; input>>q.projection>>q.blocked>>q.cost; }
  require(bool(input),"Truncated fixture");
  rcContext context(false);
  rcConfig cfg{};
  cfg.cs=float(cs); cfg.ch=float(ch); cfg.walkableSlopeAngle=float(slope);
  // Match the documented quantization, without float division at exact thresholds.
  cfg.walkableHeight=quantize(height/ch,true); cfg.walkableClimb=quantize(climb/ch,false); cfg.walkableRadius=quantize(radius/cs,true);
  cfg.minRegionArea=minArea; cfg.mergeRegionArea=mergeArea; cfg.maxVertsPerPoly=nvp;
  cfg.maxSimplificationError=float(contour/cs); cfg.maxEdgeLen=0;
  cfg.detailSampleDist=float(detailDistance); cfg.detailSampleMaxError=float(detailError);
  rcCalcBounds(vertices.data(),int(vertices.size()/3),cfg.bmin,cfg.bmax);
  cfg.bmin[1]-=cfg.ch; // Same one-voxel lower padding as MoonNav.
  cfg.bmax[1]=std::max(cfg.bmax[1],cfg.bmin[1]+cfg.ch);
  rcCalcGridSize(cfg.bmin,cfg.bmax,cfg.cs,&cfg.width,&cfg.height);
  auto solid=std::unique_ptr<rcHeightfield,decltype(&rcFreeHeightField)>(rcAllocHeightfield(),rcFreeHeightField);
  require(bool(solid),"Allocate solid heightfield");
  require(rcCreateHeightfield(&context,*solid,cfg.width,cfg.height,cfg.bmin,cfg.bmax,cfg.cs,cfg.ch),"Create heightfield");
  std::vector<unsigned char> areas(triangleCount,RC_NULL_AREA);
  rcMarkWalkableTriangles(&context,cfg.walkableSlopeAngle,vertices.data(),int(vertices.size()/3),indices.data(),triangleCount,areas.data());
  require(rcRasterizeTriangles(&context,vertices.data(),int(vertices.size()/3),indices.data(),areas.data(),triangleCount,*solid,cfg.walkableClimb),"Rasterize");
  std::vector<std::array<int,5>> rawSpans;
  for(int z=0;z<solid->height;++z) for(int x=0;x<solid->width;++x) for(auto* span=solid->spans[x+z*solid->width];span;span=span->next) rawSpans.push_back({x,z,int(span->smin),int(span->smax),span->area ? 1 : 0});
  rcFilterLowHangingWalkableObstacles(&context,cfg.walkableClimb,*solid);
  rcFilterLedgeSpans(&context,cfg.walkableHeight,cfg.walkableClimb,*solid);
  rcFilterWalkableLowHeightSpans(&context,cfg.walkableHeight,*solid);
  auto compact=std::unique_ptr<rcCompactHeightfield,decltype(&rcFreeCompactHeightfield)>(rcAllocCompactHeightfield(),rcFreeCompactHeightfield);
  require(bool(compact),"Allocate compact heightfield");
  require(rcBuildCompactHeightfield(&context,cfg.walkableHeight,cfg.walkableClimb,*solid,*compact),"Compact");
  // Normalize the default area to MoonNav's public area 1.
  for(int i=0;i<compact->spanCount;++i) if(compact->areas[i]!=RC_NULL_AREA) compact->areas[i]=1;
  for(const auto& box:boxes) rcMarkBoxArea(&context,box.low,box.high,(unsigned char)box.area,*compact);
  std::cout<<std::setprecision(10)<<"{\"grid\":["<<cfg.width<<','<<cfg.height<<"],\"solid\":[";
  for(size_t i=0;i<rawSpans.size();++i) { if(i) std::cout<<','; std::cout<<'['; for(int j=0;j<5;++j) { if(j) std::cout<<','; std::cout<<rawSpans[i][j]; } std::cout<<']'; }
  std::cout<<"],\"compact\":[";
  bool comma=false;
  for(int z=0;z<compact->height;++z) for(int x=0;x<compact->width;++x) {
    const auto& cell=compact->cells[x+z*compact->width];
    for(unsigned i=cell.index;i<cell.index+cell.count;++i) {
      if(comma) std::cout<<','; comma=true;
      const auto& s=compact->spans[i];
      std::cout<<'['<<x<<','<<z<<','<<s.y<<','<<int(s.h)<<",[";
      bool linkComma=false;
      for(int dir=0;dir<4;++dir) if(rcGetCon(s,dir)!=RC_NOT_CONNECTED) {
        const int nx=x+rcGetDirOffsetX(dir),nz=z+rcGetDirOffsetY(dir);
        const int j=int(compact->cells[nx+nz*compact->width].index)+rcGetCon(s,dir);
        if(linkComma) std::cout<<','; linkComma=true; std::cout<<j;
      }
      std::cout<<"]]";
    }
  }
  require(rcErodeWalkableArea(&context,cfg.walkableRadius,*compact),"Erode");
  require(rcBuildDistanceField(&context,*compact),"Distance");
  require(rcBuildRegions(&context,*compact,0,cfg.minRegionArea,cfg.mergeRegionArea),"Watershed");
  std::cout<<"],\"regions\":[";
  for(int i=0;i<compact->spanCount;++i) { if(i) std::cout<<','; std::cout<<'['<<int(compact->areas[i])<<','<<compact->spans[i].reg<<']'; }
  auto contours=std::unique_ptr<rcContourSet,decltype(&rcFreeContourSet)>(rcAllocContourSet(),rcFreeContourSet);
  auto polys=std::unique_ptr<rcPolyMesh,decltype(&rcFreePolyMesh)>(rcAllocPolyMesh(),rcFreePolyMesh);
  auto details=std::unique_ptr<rcPolyMeshDetail,decltype(&rcFreePolyMeshDetail)>(rcAllocPolyMeshDetail(),rcFreePolyMeshDetail);
  require(contours && polys && details,"Allocate polygon data");
  require(rcBuildContours(&context,*compact,cfg.maxSimplificationError,cfg.maxEdgeLen,*contours),"Contours");
  require(rcBuildPolyMesh(&context,*contours,cfg.maxVertsPerPoly,*polys),"Polygons");
  require(rcBuildPolyMeshDetail(&context,*polys,*compact,cfg.detailSampleDist,cfg.detailSampleMaxError,*details),"Detail mesh");
  for(int i=0;i<polys->npolys;++i) polys->flags[i]=(unsigned short)(1u << polys->areas[i]);
  // Connections use the same flag as area 1.
  for(auto& flag:offFlags) flag=2;
  dtNavMeshCreateParams params{};
  params.verts=polys->verts; params.vertCount=polys->nverts; params.polys=polys->polys;
  params.polyAreas=polys->areas; params.polyFlags=polys->flags; params.polyCount=polys->npolys; params.nvp=polys->nvp;
  params.detailMeshes=details->meshes; params.detailVerts=details->verts; params.detailVertsCount=details->nverts; params.detailTris=details->tris; params.detailTriCount=details->ntris;
  params.offMeshConVerts=offVerts.data(); params.offMeshConRad=offRadii.data(); params.offMeshConDir=offDirections.data(); params.offMeshConAreas=offAreas.data(); params.offMeshConFlags=offFlags.data(); params.offMeshConCount=int(offRadii.size());
  params.walkableHeight=float(height); params.walkableRadius=float(radius); params.walkableClimb=float(climb);
  rcVcopy(params.bmin,polys->bmin); rcVcopy(params.bmax,polys->bmax); params.cs=cfg.cs; params.ch=cfg.ch; params.buildBvTree=true;
  auto nav=std::unique_ptr<dtNavMesh,decltype(&dtFreeNavMesh)>(dtAllocNavMesh(),dtFreeNavMesh);
  auto navQuery=std::unique_ptr<dtNavMeshQuery,decltype(&dtFreeNavMeshQuery)>(dtAllocNavMeshQuery(),dtFreeNavMeshQuery);
  if(polys->npolys>0) {
    unsigned char* data=nullptr; int dataSize=0;
    require(dtCreateNavMeshData(&params,&data,&dataSize),"Create Detour data");
    require(dtStatusSucceed(nav->init(data,dataSize,DT_TILE_FREE_DATA)),"Initialize Detour mesh");
    require(dtStatusSucceed(navQuery->init(nav.get(),65535)),"Initialize Detour query");
  }
  std::cout<<"],\"polygons\":"<<polys->npolys<<",\"details\":[";
  bool detailComma=false;
  const dtNavMesh* constNav=nav.get();
  const dtMeshTile* tile=polys->npolys>0 ? constNav->getTile(0) : nullptr;
  if(tile && tile->header) for(int owner=0;owner<tile->header->detailMeshCount;++owner) {
    const auto& poly=tile->polys[owner];
    const auto& detail=tile->detailMeshes[owner];
    for(unsigned i=0;i<detail.triCount;++i) {
      if(detailComma) std::cout<<','; detailComma=true;
      std::cout<<'[';
      for(int j=0;j<3;++j) {
        if(j) std::cout<<',';
        const int index=tile->detailTris[(detail.triBase+i)*4+j];
        point(index<poly.vertCount ? &tile->verts[poly.verts[index]*3] : &tile->detailVerts[(detail.vertBase+index-poly.vertCount)*3]);
      }
      std::cout<<']';
    }
  }
  std::cout<<"],\"queries\":[";
  for(int qi=0;qi<queryCount;++qi) {
    if(qi) std::cout<<',';
    const auto& q=queries[qi]; dtQueryFilter filter;
    filter.setExcludeFlags(q.blocked ? (unsigned short)(1u<<q.blocked) : 0); filter.setAreaCost(2,q.cost);
    const float ext[3]={q.projection,q.projection,q.projection}; float a[3]{},b[3]{}; dtPolyRef ar=0,br=0;
    if(polys->npolys>0) { navQuery->findNearestPoly(q.a,ext,&filter,&ar,a); navQuery->findNearestPoly(q.b,ext,&filter,&br,b); }
    auto distance=[](const float* a,const float* b) { float sum=0; for(int i=0;i<3;++i) sum+=(a[i]-b[i])*(a[i]-b[i]); return std::sqrt(sum); };
    bool ok=ar && br && distance(a,q.a)<=q.projection+1e-5f && distance(b,q.b)<=q.projection+1e-5f;
    std::vector<dtPolyRef> path(65535); int pathCount=0;
    if(ok) { auto status=navQuery->findPath(ar,br,a,b,&filter,path.data(),&pathCount,int(path.size())); require(!dtStatusDetail(status,DT_OUT_OF_NODES),"Reference query out of nodes"); ok=dtStatusSucceed(status) && pathCount>0 && path[pathCount-1]==br; }
    std::cout<<"{\"ok\":"<<(ok?"true":"false")<<",\"points\":[";
    if(ok) {
      std::vector<float> points(65535*3); std::vector<unsigned char> flags(65535); std::vector<dtPolyRef> refs(65535); int n=0;
      require(dtStatusSucceed(navQuery->findStraightPath(a,b,path.data(),pathCount,points.data(),flags.data(),refs.data(),&n,65535,DT_STRAIGHTPATH_ALL_CROSSINGS)),"Straight path");
      for(int i=0;i<n;++i) { if(i) std::cout<<','; point(&points[i*3]); }
    }
    std::cout<<"]}";
  }
  std::cout<<"]}\n";
  return 0;
} catch(const std::exception& error) { std::cerr<<error.what()<<'\n'; return 1; }
